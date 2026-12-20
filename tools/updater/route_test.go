package main

import (
	"bytes"
	"compress/gzip"
	"context"
	"crypto/ed25519"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"sync/atomic"
	"testing"
)

func TestRoutes(t *testing.T) {
	pub, priv, e := ed25519.GenerateKey(nil)
	must(t, e)
	exe := []byte("existing engine")
	kept := append(bytes.Repeat([]byte{77}, 1<<20), 0x93, 0x4e, 0x03)
	add := []byte("changed scenery")
	var packed bytes.Buffer
	writer := gzip.NewWriter(&packed)
	_, e = writer.Write(add)
	must(t, e)
	must(t, writer.Close())
	content := append(bytes.Clone(kept), add...)
	archive, item := pack(t, map[string][]byte{"majo-client.exe": exe, "majo-client.pck": content})
	route, err := json.Marshal(plan{
		hash(exe):     {{Hash: hash(exe), Size: len(exe)}},
		hash(content): {{Hash: hash(kept), Size: len(kept)}, {Hash: hash(add), Size: len(add), Web: hash(packed.Bytes())}},
	})
	must(t, err)
	manifest, err := json.Marshal(release{Serial: 5, Tag: "client-v0.3.2-test", Route: hash(route), Files: map[string]fileSpec{"windows": item}})
	must(t, err)
	sig := ed25519.Sign(priv, manifest)
	feed, err := json.Marshal(signedFeed{manifest, sig})
	must(t, err)
	for _, mode := range []string{"site", "partial", "bad-block", "bad-plan", "offline-site", "broken-both", "cancel", "github-manifest", "bad-signature"} {
		t.Run(mode, func(t *testing.T) {
			dir := t.TempDir()
			l := launcher{filepath.Join(dir, "store"), filepath.Join(dir, "majo-client.exe"), "windows", 3, pub, nil}
			must(t, os.MkdirAll(l.file("blocks"), 0700))
			must(t, os.WriteFile(l.bundled, exe, 0700))
			must(t, os.WriteFile(filepath.Join(dir, "majo-client.pck"), append(bytes.Clone(kept), []byte("previous scenery")...), 0600))
			if mode == "partial" {
				must(t, os.WriteFile(filepath.Join(l.file("blocks"), hash(add)), add, 0600))
			}
			ctx, cancel := context.WithCancel(t.Context())
			defer cancel()
			var chunks, full, plans atomic.Int32
			l.client = &http.Client{Transport: mock(func(req *http.Request) (*http.Response, error) {
				switch req.URL.String() {
				case channel:
					if mode == "github-manifest" || mode == "bad-signature" {
						return reply(503, nil), nil
					}
					return reply(200, feed), nil
				case githubSite + "release.json":
					return reply(200, manifest), nil
				case githubSite + "release.sig":
					if mode == "bad-signature" {
						return reply(200, []byte("AAAA")), nil
					}
					return reply(200, []byte(base64.StdEncoding.EncodeToString(sig))), nil
				case siteRoot + "updates/" + hash(route) + ".json":
					plans.Add(1)
					if mode == "bad-plan" {
						return reply(200, []byte("{}")), nil
					}
					if mode == "offline-site" || mode == "broken-both" {
						return reply(503, nil), nil
					}
					return reply(200, route), nil
				case siteRoot + "play/pieces/" + hash(packed.Bytes()) + ".bin":
					chunks.Add(1)
					if mode == "bad-block" {
						return reply(200, []byte("bad")), nil
					}
					if mode == "cancel" {
						cancel()
						return nil, ctx.Err()
					}
					return reply(200, packed.Bytes()), nil
				case releases + "client-v0.3.2-test/majo-windows.zip":
					full.Add(1)
					if mode == "broken-both" {
						return reply(200, bytes.Repeat([]byte{3}, len(archive))), nil
					}
					return reply(200, archive), nil
				default:
					t.Errorf("unnecessary request %s", req.URL)
					return reply(410, nil), nil
				}
			})}
			l.update(ctx, l.read())
			switch mode {
			case "bad-signature", "cancel", "broken-both":
				if l.read().Pending != 0 || mode != "broken-both" && full.Load() != 0 || mode == "bad-signature" && plans.Load() != 0 {
					t.Fatal("untrusted or cancelled transfer accepted")
				}
				return
			case "bad-plan", "bad-block", "offline-site":
				if full.Load() != 1 {
					t.Fatal("did not use the release fallback")
				}
			case "partial":
				if chunks.Load() != 0 || full.Load() != 0 {
					t.Fatal("did not resume good block")
				}
			default:
				if chunks.Load() != 1 || full.Load() != 0 {
					t.Fatal("expected only one new block from site")
				}
			}
			if l.read().Pending != 5 {
				t.Fatal("not staged")
			}
			_, e := l.installed(5)
			must(t, e)
			if !matches(filepath.Join(dir, "majo-client.pck"), hash(append(bytes.Clone(kept), []byte("previous scenery")...))) {
				t.Fatal("installation changed")
			}
			if _, err := os.Stat(l.file("blocks")); !os.IsNotExist(err) {
				t.Fatal("left cached data")
			}
		})
	}
}

// Read the signed channel through a local site or from production. Exercise
// old and new game payloads without replacing any installed build or save.
func TestDesktopPieces(t *testing.T) {
	base, bin := os.Getenv("MAJO_TEST_SITE"), os.Getenv("MAJO_TEST_GAME")
	if base == "" || bin == "" {
		t.Skip("requires staged site and previous game")
	}
	l := launcher{t.TempDir(), bin, platform(), 1, publicKey(), httpClient()}
	network := l.client.Transport
	var chunks, transferred atomic.Int64
	l.client.Transport = mock(func(req *http.Request) (*http.Response, error) {
		if !strings.HasPrefix(req.URL.String(), siteRoot) {
			t.Errorf("unexpected fallback %s", req.URL)
			return nil, invalid
		}
		var response *http.Response
		if base == "public" {
			var e error
			response, e = network.RoundTrip(req)
			if e != nil {
				return nil, e
			}
		} else {
			data, e := os.ReadFile(filepath.Join(base, filepath.FromSlash(strings.TrimPrefix(req.URL.String(), siteRoot))))
			if e != nil {
				return nil, e
			}
			response = reply(200, data)
		}
		if strings.HasSuffix(req.URL.Path, ".bin") {
			chunks.Add(1)
			transferred.Add(response.ContentLength)
		}
		return response, nil
	})
	r, err := l.stage(t.Context(), 1)
	must(t, err)
	if r < 4 {
		t.Fatal("wrong build", r)
	}
	_, err = l.installed(r)
	must(t, err)
	if os.Getenv("MAJO_TEST_IDENTICAL") == "1" && chunks.Load() != 0 {
		t.Fatal("redownloaded unchanged game")
	}
	t.Logf("verified build %d from %d pieces, %d bytes", r, chunks.Load(), transferred.Load())
}

func TestMigrationIsolation(t *testing.T) {
	dir := t.TempDir()
	l := launcher{root: filepath.Join(dir, "MajoJourney", "desktop-v1", "v2")}
	must(t, os.MkdirAll(l.root, 0700))
	if l.home() != filepath.Dir(l.root) || l.file("disabled") != filepath.Join(l.home(), "disabled") {
		t.Fatal("lost the original settings toggle")
	}
	old := launcher{root: l.home()}
	must(t, old.save(state{Active: 1, Trying: 4}))
	must(t, l.save(state{Pending: 5}))
	if old.read().Failed != 4 || l.read().Pending != 5 {
		t.Fatal("v1 state was overwritten")
	}
	if _, _, e := previous(old.root, "windows", func() (string, error) { return "", fmt.Errorf("unexpected parent lookup") }); e == nil {
		t.Fatal("accepted missing v1 game")
	}
}

// The accelerated path cannot infer executable bits from a ZIP. Do not mark
// the resources next to the signed hand adapter as executable.
func TestMacHelperMode(t *testing.T) {
	if os.PathSeparator != '/' {
		t.Skip("Unix executable bits")
	}
	dir := filepath.Join(t.TempDir(), "Journey.app", "Contents")
	for _, tc := range []struct {
		name string
		exec bool
	}{
		{"MacOS/Game", true},
		{"Helpers/MajoHand", true},
		{"Helpers/Other", false},
		{"Resources/MajoHand", false},
	} {
		dest := filepath.Join(dir, tc.name)
		must(t, (launcher{}).fill(context.Background(), dest, "", nil, func(int) {}))
		stat, err := os.Stat(dest)
		must(t, err)
		if (stat.Mode().Perm()&0100 != 0) != tc.exec {
			t.Errorf("%s unexpected mode %v", tc.name, stat.Mode())
		}
	}
}
