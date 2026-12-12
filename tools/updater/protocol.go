package main

import (
	"archive/zip"
	"context"
	"crypto/ed25519"
	"crypto/sha256"
	"crypto/x509"
	_ "embed"
	"encoding/hex"
	"encoding/json"
	"encoding/pem"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"regexp"
	"runtime"
	"strconv"
	"strings"
	"time"
)

//go:embed public.pem
var embeddedKey []byte

//go:embed build.txt
var embeddedBuild string

const channel = "https://weikezhang.cn/majo-no-tabitabi/client-update.json"
const releases = "https://github.com/shoal-rat/majo-no-tabitabi/releases/download/"
const maxFeed = 256 << 10

var tagPattern = regexp.MustCompile("^client-v[0-9]+[.][0-9]+[.][0-9]+(-[a-z0-9.-]+)?$")
var invalid = errors.New("update did not pass verification")

type fileSpec struct {
	Bytes  int64
	SHA256 string
	Game   map[string]string
}
type release struct {
	Serial int
	Tag    string
	Files  map[string]fileSpec
}
type signedFeed struct {
	Data      []byte
	Signature []byte
}

func publicKey() ed25519.PublicKey {
	block, _ := pem.Decode(embeddedKey)
	if block == nil {
		return nil
	}
	key, _ := x509.ParsePKIXPublicKey(block.Bytes)
	pub, _ := key.(ed25519.PublicKey)
	return pub
}
func platform() string {
	if runtime.GOOS == "darwin" {
		return "macos"
	}
	return "windows"
}
func check(data []byte, key ed25519.PublicKey, target string) (release, error) {
	var f signedFeed
	var r release
	if len(data) > maxFeed || json.Unmarshal(data, &f) != nil || len(key) != ed25519.PublicKeySize ||
		!ed25519.Verify(key, f.Data, f.Signature) || json.Unmarshal(f.Data, &r) != nil ||
		!tagPattern.MatchString(r.Tag) || r.Serial < 1 {
		return release{}, invalid
	}
	item := r.Files[target]
	if item.Bytes < 1 || item.Bytes > 2<<30 || !digest(item.SHA256) || len(item.Game) == 0 || len(item.Game) > 512 {
		return release{}, invalid
	}
	for name, hash := range item.Game {
		if !fs.ValidPath(name) || name == "." || strings.ContainsAny(name, "\\:\x00") || !filepath.IsLocal(name) || !digest(hash) {
			return release{}, invalid
		}
	}
	return r, nil
}
func digest(s string) bool { _, err := hex.DecodeString(s); return len(s) == 64 && err == nil }
func allowed(u *url.URL) bool {
	if u.Scheme != "https" || u.User != nil || u.Port() != "" {
		return false
	}
	switch u.Host {
	case "weikezhang.cn", "github.com", "release-assets.githubusercontent.com", "objects.githubusercontent.com":
		return true
	}
	return false
}
func httpClient() *http.Client {
	transport := http.DefaultTransport.(*http.Transport).Clone()
	transport.DisableCompression = true
	transport.ResponseHeaderTimeout = 20 * time.Second
	return &http.Client{Transport: transport, Timeout: 2 * time.Hour, CheckRedirect: func(req *http.Request, via []*http.Request) error {
		if len(via) > 6 || !allowed(req.URL) {
			return invalid
		}
		return nil
	}}
}
func fetch(ctx context.Context, client *http.Client, address string, start int64) (*http.Response, error) {
	req, err := http.NewRequestWithContext(ctx, "GET", address, nil)
	if err != nil || !allowed(req.URL) {
		return nil, invalid
	}
	req.Header.Set("User-Agent", "MajoJourney-Desktop/1")
	if start > 0 {
		req.Header.Set("Range", fmt.Sprintf("bytes=%d-", start))
	}
	return client.Do(req)
}
func latest(ctx context.Context, client *http.Client) ([]byte, error) {
	ctx, cancel := context.WithTimeout(ctx, 15*time.Second)
	defer cancel()
	res, err := fetch(ctx, client, channel, 0)
	if err != nil {
		return nil, err
	}
	defer res.Body.Close()
	if res.StatusCode != 200 {
		return nil, errors.New("feed unavailable")
	}
	return io.ReadAll(io.LimitReader(res.Body, maxFeed+1))
}
func matches(name, want string) bool {
	f, err := os.Open(name)
	if err != nil {
		return false
	}
	defer f.Close()
	h := sha256.New()
	_, err = io.Copy(h, f)
	return err == nil && hex.EncodeToString(h.Sum(nil)) == want
}

// A partial download is never installed or executed. Resume only at the exact
// byte requested. GitHub/CDN may ignore Range, in which case start from zero.
func download(ctx context.Context, client *http.Client, address, path string, item fileSpec, report func(string)) error {
	var n int64
	if st, err := os.Lstat(path); err == nil {
		if !st.Mode().IsRegular() {
			return invalid
		}
		n = st.Size()
		if n >= item.Bytes {
			if n == item.Bytes && matches(path, item.SHA256) {
				return nil
			}
			if err = os.Remove(path); err != nil {
				return err
			}
			n = 0
		}
	}
	res, err := fetch(ctx, client, address, n)
	if err != nil {
		return err
	}
	defer res.Body.Close()
	flags := os.O_CREATE | os.O_WRONLY
	switch res.StatusCode {
	case http.StatusOK:
		n = 0
		flags |= os.O_TRUNC
	case http.StatusPartialContent:
		if res.Header.Get("Content-Range") != fmt.Sprintf("bytes %d-%d/%d", n, item.Bytes-1, item.Bytes) {
			return invalid
		}
		flags |= os.O_APPEND
	case http.StatusRequestedRangeNotSatisfiable:
		os.Remove(path)
		return errors.New("retry without range")
	default:
		return fmt.Errorf("download HTTP %d", res.StatusCode)
	}
	if res.ContentLength >= 0 && res.ContentLength != item.Bytes-n {
		return invalid
	}
	f, err := os.OpenFile(path, flags, 0600)
	if err != nil {
		return err
	}
	reader := io.LimitReader(res.Body, item.Bytes-n+1)
	last := int64(-1)
	for n < item.Bytes {
		if err = ctx.Err(); err != nil {
			break
		}
		if pct := n * 100 / item.Bytes; pct != last {
			report("downloading " + strconv.FormatInt(pct, 10))
			last = pct
		}
		var read int64
		read, err = io.CopyN(f, reader, min(1<<20, item.Bytes-n))
		n += read
		if err != nil {
			break
		}
	}
	if err == nil {
		var one [1]byte
		if _, e := reader.Read(one[:]); e != io.EOF {
			err = invalid
		}
	}
	if e := f.Close(); err == nil {
		err = e
	}
	if err != nil {
		return err
	}
	if n != item.Bytes || !matches(path, item.SHA256) {
		os.Remove(path)
		return invalid
	}
	return nil
}

func prefix(target string) string {
	if target == "macos" {
		return "Majo.app/Contents/Helpers/"
	}
	return "game/"
}
func executable(dir, target string) (string, error) {
	if target == "windows" {
		return filepath.Join(dir, "majo-client.exe"), nil
	}
	entries, err := os.ReadDir(filepath.Join(dir, "Journey.app", "Contents", "MacOS"))
	if err != nil || len(entries) != 1 || !entries[0].Type().IsRegular() {
		return "", invalid
	}
	return filepath.Join(dir, "Journey.app", "Contents", "MacOS", entries[0].Name()), nil
}
func extractOne(z *zip.File, dest, hash string) error {
	if err := os.MkdirAll(filepath.Dir(dest), 0700); err != nil {
		return err
	}
	src, err := z.Open()
	if err != nil {
		return err
	}
	defer src.Close()
	mode := os.FileMode(0600)
	if z.Mode()&0111 != 0 {
		mode = 0700
	}
	f, err := os.OpenFile(dest, os.O_CREATE|os.O_EXCL|os.O_WRONLY, mode)
	if err != nil {
		return err
	}
	h := sha256.New()
	n, err := io.Copy(io.MultiWriter(f, h), io.LimitReader(src, int64(z.UncompressedSize64)+1))
	closeErr := f.Close()
	if err != nil || n != int64(z.UncompressedSize64) || hex.EncodeToString(h.Sum(nil)) != hash {
		return invalid
	}
	return closeErr
}
func extract(ctx context.Context, archive, dir, target string, item fileSpec) error {
	z, err := zip.OpenReader(archive)
	if err != nil {
		return invalid
	}
	defer z.Close()
	var total uint64
	seen := map[string]bool{}
	for _, f := range z.File {
		if err := ctx.Err(); err != nil {
			return err
		}
		if !fs.ValidPath(f.Name) || strings.ContainsAny(f.Name, "\\:\x00") || !f.Mode().IsRegular() {
			return invalid
		}
		_, name, ok := strings.Cut(f.Name, "/")
		if !ok || !strings.HasPrefix(name, prefix(target)) {
			continue
		}
		name = strings.TrimPrefix(name, prefix(target))
		hash, ok := item.Game[name]
		if !ok || seen[name] || f.UncompressedSize64 > 2<<30 {
			return invalid
		}
		seen[name] = true
		total += f.UncompressedSize64
		if total > 3<<30 {
			return invalid
		}
		if err = extractOne(f, filepath.Join(dir, filepath.FromSlash(name)), hash); err != nil {
			return err
		}
	}
	if len(seen) != len(item.Game) {
		return invalid
	}
	return nil
}

// Revalidate the entire installed game, including libraries and the pack.
// Reject extra files and links before starting a cached program.
func verifyTree(dir string, item fileSpec) error {
	count := 0
	err := filepath.WalkDir(dir, func(name string, d fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		if d.IsDir() {
			return nil
		}
		rel, err := filepath.Rel(dir, name)
		if err != nil || !d.Type().IsRegular() {
			return invalid
		}
		hash, ok := item.Game[filepath.ToSlash(rel)]
		if !ok || !matches(name, hash) {
			return invalid
		}
		count++
		return nil
	})
	if err != nil || count != len(item.Game) {
		return invalid
	}
	return nil
}
