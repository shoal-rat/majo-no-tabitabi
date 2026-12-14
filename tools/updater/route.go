package main

// Desktop updates use the existing installed files as a read-only source.
// A missing, stalled or invalid site transfer can only fall back to the full
// release URL and game inventory from the same signed manifest.
import (
	"bytes"
	"compress/gzip"
	"context"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"
)

const siteRoot = "https://weikezhang.cn/majo-no-tabitabi/"
const githubSite = "https://raw.githubusercontent.com/shoal-rat/majo-no-tabitabi/main/site/"
const block = 4 << 20

type piece struct {
	Hash, Web string
	Size      int
	Plain     bool
}

type plan map[string][]piece

func sum(b []byte) string { d := sha256.Sum256(b); return hex.EncodeToString(d[:]) }

func getSmall(ctx context.Context, c *http.Client, url string, limit int64) ([]byte, error) {
	res, err := fetch(ctx, c, url, 0)
	if err != nil {
		return nil, err
	}
	defer res.Body.Close()
	if res.StatusCode != http.StatusOK || res.ContentLength > limit {
		return nil, fmt.Errorf("response %d", res.StatusCode)
	}
	b, err := io.ReadAll(io.LimitReader(res.Body, limit+1))
	if int64(len(b)) > limit {
		return nil, invalid
	}
	return b, err
}

func (l launcher) resolve(ctx context.Context) ([]byte, release, error) {
	b, err := latest(ctx, l.client)
	var r release
	if err == nil {
		r, err = check(b, l.key, l.target)
		if err == nil {
			return b, r, nil
		}
	}
	if ctx.Err() != nil {
		return nil, release{}, ctx.Err()
	}
	// A Pages outage must not make the fallback unreachable. The raw GitHub
	// response is untrusted until the same pinned Ed25519 verification succeeds.
	timeout, cancel := context.WithTimeout(ctx, 20*time.Second)
	defer cancel()
	raw, e := getSmall(timeout, l.client, githubSite+"release.json", maxFeed)
	if e == nil {
		var sig []byte
		sig, e = getSmall(timeout, l.client, githubSite+"release.sig", 256)
		if e == nil {
			signature, bad := base64.StdEncoding.DecodeString(strings.TrimSpace(string(sig)))
			if bad != nil {
				return nil, release{}, invalid
			}
			b, e = json.Marshal(signedFeed{raw, signature})
			if e != nil {
				return nil, release{}, e
			}
			r, e = check(b, l.key, l.target)
			return b, r, e
		}
	}
	if errors.Is(err, invalid) {
		return nil, release{}, invalid
	}
	return nil, release{}, fmt.Errorf("offline: %w", e)
}

func (l launcher) getPlan(ctx context.Context, r release) (plan, error) {
	if !digest(r.Route) {
		return nil, invalid
	}
	t, cancel := context.WithTimeout(ctx, 15*time.Second)
	defer cancel()
	b, err := getSmall(t, l.client, siteRoot+"updates/"+r.Route+".json", 1<<20)
	if err != nil {
		return nil, err
	}
	var p plan
	if sum(b) != r.Route || json.Unmarshal(b, &p) != nil {
		return nil, invalid
	}
	total := int64(0)
	for _, h := range r.Files[l.target].Game {
		seq, ok := p[h]
		if !ok {
			return nil, invalid
		}
		for _, v := range seq {
			if !digest(v.Hash) || v.Size <= 0 || v.Size > block || (v.Web != "" && !digest(v.Web)) {
				return nil, invalid
			}
			total += int64(v.Size)
			if total > 3<<30 {
				return nil, invalid
			}
		}
	}
	return p, nil
}

func (l launcher) fetchPiece(ctx context.Context, v piece) ([]byte, error) {
	url := siteRoot + "updates/" + v.Hash + ".bin"
	if v.Web != "" {
		url = siteRoot + "play/pieces/" + v.Web + ".bin"
	}
	t, cancel := context.WithTimeout(ctx, 35*time.Second)
	defer cancel()
	b, err := getSmall(t, l.client, url, block+65536)
	if err != nil {
		return nil, err
	}
	if v.Web != "" && sum(b) != v.Web {
		return nil, invalid
	}
	if !v.Plain {
		z, err := gzip.NewReader(bytes.NewReader(b))
		if err != nil {
			return nil, invalid
		}
		b, err = io.ReadAll(io.LimitReader(z, int64(v.Size)+1))
		e := z.Close()
		if err != nil || e != nil {
			return nil, invalid
		}
	}
	if len(b) != v.Size || sum(b) != v.Hash {
		return nil, invalid
	}
	return b, nil
}

// Find unchanged PCK chunks even when an edit shifted all later offsets.
// Match client/tools/web/build.py's 1–4 MiB content-defined boundaries.
func localIndex(ctx context.Context, f *os.File, pck bool) (map[string]int64, error) {
	index := map[string]int64{}
	buf := make([]byte, block)
	var start int64
	for {
		if err := ctx.Err(); err != nil {
			return nil, err
		}
		n, err := f.ReadAt(buf, start)
		if err != nil && err != io.EOF {
			return nil, err
		}
		if n == 0 {
			break
		}
		if pck {
			for i := 1 << 20; i+2 < n; {
				j := bytes.IndexByte(buf[i:n-2], 0x93)
				if j < 0 {
					break
				}
				i += j
				if buf[i+1] == 0x4e && buf[i+2] < 16 {
					n = i + 3
					break
				}
				i++
			}
		}
		index[sum(buf[:n])] = start
		start += int64(n)
	}
	return index, nil
}

type job struct {
	piece
	offset int64
}

func (l launcher) fill(ctx context.Context, path, old string, seq []piece, advance func(int)) error {
	if err := os.MkdirAll(filepath.Dir(path), 0700); err != nil {
		return err
	}
	mode := os.FileMode(0600)
	if strings.HasSuffix(path, ".exe") || filepath.Base(filepath.Dir(path)) == "MacOS" ||
		strings.HasSuffix(filepath.ToSlash(path), "/Journey.app/Contents/Helpers/MajoHand") {
		mode = 0700
	}
	target, err := os.OpenFile(path, os.O_CREATE|os.O_EXCL|os.O_WRONLY, mode)
	if err != nil {
		return err
	}
	defer target.Close()
	var from *os.File
	var index map[string]int64
	if st, e := os.Lstat(old); e == nil && st.Mode().IsRegular() && st.Size() <= 2<<30 {
		if from, e = os.Open(old); e == nil {
			defer from.Close()
			index, _ = localIndex(ctx, from, strings.HasSuffix(path, ".pck"))
		}
	}
	pool, cancel := context.WithCancel(ctx)
	defer cancel()
	jobs := make(chan job, len(seq))
	var pos int64
	for _, part := range seq {
		jobs <- job{part, pos}
		pos += int64(part.Size)
	}
	close(jobs)
	var wg sync.WaitGroup
	first := make(chan error, 1)
	worker := func(j job) error {
		if err := pool.Err(); err != nil {
			return err
		}
		var data []byte
		if offset, ok := index[j.Hash]; ok {
			b := make([]byte, j.Size)
			if _, e := from.ReadAt(b, offset); e == nil && sum(b) == j.Hash {
				data = b
			}
		}
		part := filepath.Join(l.file("blocks"), j.Hash)
		if data == nil {
			if st, e := os.Lstat(part); e == nil && st.Mode().IsRegular() && st.Size() == int64(j.Size) {
				if b, e := os.ReadFile(part); e == nil && len(b) == j.Size && sum(b) == j.Hash {
					data = b
				}
			}
		}
		if data == nil {
			b, e := l.fetchPiece(pool, j.piece)
			if e != nil && pool.Err() == nil && !errors.Is(e, invalid) {
				b, e = l.fetchPiece(pool, j.piece)
			}
			if e != nil {
				return e
			}
			data = b
			// Keep only verified network blocks across interruptions. A cache
			// quota error does not invalidate a verified in-memory piece.
			_ = write(part, data)
		}
		if err := pool.Err(); err != nil {
			return err
		}
		if _, e := target.WriteAt(data, j.offset); e != nil {
			return e
		}
		advance(j.Size)
		return nil
	}
	for i := 0; i < min(6, len(seq)); i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			for j := range jobs {
				if e := worker(j); e != nil {
					select {
					case first <- e:
					default:
					}
					cancel()
					return
				}
			}
		}()
	}
	wg.Wait()
	select {
	case e := <-first:
		return e
	default:
	}
	if ctx.Err() != nil {
		return ctx.Err()
	}
	return target.Close()
}

func (l launcher) fast(ctx context.Context, r release, dest string) error {
	p, e := l.getPlan(ctx, r)
	if e != nil {
		return e
	}
	files := r.Files[l.target]
	source := filepath.Dir(l.bundled)
	if l.target == "macos" {
		source = filepath.Clean(filepath.Join(source, "../../.."))
	}
	if n := l.read().Active; n > l.build {
		source = filepath.Join(l.version(n), "game")
	}
	if e = os.MkdirAll(l.file("blocks"), 0700); e != nil {
		return e
	}
	var size, done int64
	for _, hash := range files.Game {
		for _, part := range p[hash] {
			size += int64(part.Size)
		}
	}
	var mu sync.Mutex
	last := int64(-1)
	advance := func(n int) {
		mu.Lock()
		defer mu.Unlock()
		done += int64(n)
		if pct := done * 99 / max(size, 1); pct != last {
			last = pct
			l.report(fmt.Sprintf("downloading %d", pct))
		}
	}
	for name, h := range files.Game {
		if err := ctx.Err(); err != nil {
			return err
		}
		rel := filepath.FromSlash(name)
		if e = l.fill(ctx, filepath.Join(dest, rel), filepath.Join(source, rel), p[h], advance); e != nil {
			return e
		}
	}
	return verifyTree(dest, files)
}
