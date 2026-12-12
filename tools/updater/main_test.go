package main

import (
	"archive/zip"
	"bytes"
	"context"
	"crypto/ed25519"
	"crypto/sha256"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"
	"time"
)

type mock func(*http.Request) (*http.Response, error)

func (m mock) RoundTrip(r *http.Request) (*http.Response, error) { return m(r) }
func reply(status int, data []byte) *http.Response {
	return &http.Response{StatusCode: status, Header: http.Header{}, Body: io.NopCloser(bytes.NewReader(data)), ContentLength: int64(len(data))}
}
func must(t *testing.T, e error) {
	t.Helper()
	if e != nil {
		t.Fatal(e)
	}
}
func hash(data []byte) string { return fmt.Sprintf("%x", sha256.Sum256(data)) }
func signed(t *testing.T, key ed25519.PrivateKey, n int, item fileSpec) []byte {
	raw, e := json.Marshal(release{Serial: n, Tag: "client-v0.3.0-test.1", Files: map[string]fileSpec{"windows": item}})
	must(t, e)
	data, e := json.Marshal(signedFeed{raw, ed25519.Sign(key, raw)})
	must(t, e)
	return data
}

func TestTrust(t *testing.T) {
	pub, priv, e := ed25519.GenerateKey(nil)
	must(t, e)
	item := fileSpec{100, hash(nil), map[string]string{"majo-client.exe": hash(nil)}}
	data := signed(t, priv, 2, item)
	_, e = check(data, pub, "windows")
	must(t, e)
	if _, e = check(data, publicKey(), "windows"); e == nil {
		t.Fatal("accepted another signer")
	}
	if _, e = check(data, pub, "macos"); e == nil {
		t.Fatal("wrong platform")
	}
	if _, e = check(append(data, make([]byte, maxFeed)...), pub, "windows"); e == nil {
		t.Fatal("unbounded manifest")
	}
	for _, evil := range []string{"../game", "a/../b", "/bin", "a\\b", "C:/evil", "."} {
		item.Game = map[string]string{evil: hash(nil)}
		if _, e = check(signed(t, priv, 2, item), pub, "windows"); e == nil {
			t.Fatal(evil)
		}
	}
	for _, bad := range []string{"http://github.com/a", "https://github.com.evil.test/", "https://github.com@localhost/", "https://github.com:8080/"} {
		u, _ := url.Parse(bad)
		if allowed(u) {
			t.Fatal(bad)
		}
	}
}

func TestNetworkRecovery(t *testing.T) {
	data := []byte("New desktop package")
	spec := fileSpec{int64(len(data)), hash(data), nil}
	for _, mode := range []string{"resume", "ignored", "mismatch", "damaged", "interrupted", "excess"} {
		t.Run(mode, func(t *testing.T) {
			file := filepath.Join(t.TempDir(), "download.part")
			must(t, os.WriteFile(file, data[:4], 0600))
			client := &http.Client{Transport: mock(func(r *http.Request) (*http.Response, error) {
				if r.Header.Get("Range") != "bytes=4-" {
					t.Fatal("missing Range")
				}
				res := reply(206, data[4:])
				res.Header.Set("Content-Range", fmt.Sprintf("bytes 4-%d/%d", len(data)-1, len(data)))
				switch mode {
				case "ignored":
					return reply(200, data), nil
				case "mismatch":
					res.Header.Set("Content-Range", "bytes 0-3/19")
				case "damaged":
					return reply(200, bytes.Repeat([]byte("x"), len(data))), nil
				case "interrupted":
					res.Body = io.NopCloser(bytes.NewReader(data[4:7]))
				case "excess":
					res = reply(200, append(data, 1))
					res.ContentLength = -1
				}
				return res, nil
			})}
			err := download(context.Background(), client, releases+"demo", file, spec, func(string) {})
			if mode == "resume" || mode == "ignored" {
				must(t, err)
				if !matches(file, hash(data)) {
					t.Fatal("wrong contents")
				}
			} else if err == nil {
				t.Fatal("accepted invalid transfer")
			}
			if mode == "interrupted" && !matches(file, hash(data[:7])) {
				t.Fatal("lost partial data")
			}
		})
	}
}

func pack(t *testing.T, game map[string][]byte) ([]byte, fileSpec) {
	var data bytes.Buffer
	w := zip.NewWriter(&data)
	spec := fileSpec{Game: map[string]string{}}
	for name, content := range game {
		header := &zip.FileHeader{Name: "preview/game/" + name}
		header.SetMode(0755)
		f, e := w.CreateHeader(header)
		must(t, e)
		_, e = f.Write(content)
		must(t, e)
		spec.Game[name] = hash(content)
	}
	must(t, w.Close())
	spec.SHA256 = hash(data.Bytes())
	spec.Bytes = int64(data.Len())
	return data.Bytes(), spec
}

func TestArchive(t *testing.T) {
	for _, mode := range []string{"traversal", "unlisted", "missing", "mismatch"} {
		t.Run(mode, func(t *testing.T) {
			files := map[string][]byte{"majo-client.exe": []byte("demo")}
			if mode == "traversal" {
				files["../outside"] = nil
			}
			data, spec := pack(t, files)
			switch mode {
			case "unlisted":
				delete(spec.Game, "majo-client.exe")
			case "missing":
				spec.Game["missing"] = hash(nil)
			case "mismatch":
				spec.Game["majo-client.exe"] = hash(nil)
			}
			root := t.TempDir()
			a := filepath.Join(root, "app.zip")
			must(t, os.WriteFile(a, data, 0600))
			if extract(context.Background(), a, filepath.Join(root, "out"), "windows", spec) == nil {
				t.Fatal("accepted bad archive")
			}
			if _, e := os.Stat(filepath.Join(root, "outside")); !os.IsNotExist(e) {
				t.Fatal("escaped")
			}
		})
	}
}

// The subprocess is this test binary running only a fake game. It simulates the
// same title acknowledgement the real export sends, including a failed boot.
func TestGame(t *testing.T) {
	home := os.Getenv("MAJO_UPDATE_HOME")
	if os.Getenv("MAJO_TEST_CHILD") != "1" || home == "" {
		t.SkipNow()
	}
	label, _ := os.ReadFile("majo-client.pck")
	f, e := os.OpenFile(filepath.Join(home, "history"), os.O_CREATE|os.O_APPEND|os.O_WRONLY, 0600)
	must(t, e)
	fmt.Fprintln(f, "play"+string(label))
	f.Close()
	if string(label) == "broken" {
		os.Exit(9)
	}
	must(t, os.WriteFile(filepath.Join(home, "started"), []byte("ready"), 0600))
	if os.Getenv("MAJO_WAIT_FOR_DOWNLOAD") == "1" {
		for i := 0; i < 250; i++ {
			text, _ := os.ReadFile(filepath.Join(home, "status"))
			if string(text) == "ready" {
				return
			}
			time.Sleep(50 * time.Millisecond)
		}
		t.Fatal("download timed out")
	}
}

func TestLifecycle(t *testing.T) {
	self, e := os.Executable()
	must(t, e)
	program, e := os.ReadFile(self)
	must(t, e)
	pub, key, e := ed25519.GenerateKey(nil)
	must(t, e)
	l := launcher{t.TempDir(), self, "windows", 1, pub, nil}
	args := []string{"-test.run=^TestGame$"}
	t.Setenv("MAJO_TEST_CHILD", "1")
	t.Setenv("MAJO_WAIT_FOR_DOWNLOAD", "1")
	serve := func(n int, label string) {
		data, spec := pack(t, map[string][]byte{"majo-client.exe": program, "majo-client.pck": []byte(label)})
		feed := signed(t, key, n, spec)
		l.client = &http.Client{Transport: mock(func(req *http.Request) (*http.Response, error) {
			if req.URL.String() == channel {
				return reply(200, feed), nil
			}
			if req.URL.String() != releases+"client-v0.3.0-test.1/majo-windows.zip" {
				t.Error("wrong package")
			}
			return reply(200, data), nil
		})}
	}
	play := func() {
		t.Helper()
		if code := l.launch(args); code != 0 {
			t.Fatal("failed", code)
		}
	}
	serve(2, "v2")
	play()
	if s := l.read(); s.Pending != 2 || s.Active != 0 {
		t.Fatalf("not staged: %+v", s)
	}
	t.Setenv("MAJO_WAIT_FOR_DOWNLOAD", "0")
	must(t, os.WriteFile(l.file("disabled"), nil, 0600))
	play()
	if l.read().Pending != 2 {
		t.Fatal("disabled client upgraded")
	}
	must(t, os.Remove(l.file("disabled")))
	play()
	if l.read().Active != 2 {
		t.Fatal("new release not activated")
	}
	l.client = &http.Client{Transport: mock(func(r *http.Request) (*http.Response, error) { return nil, fmt.Errorf("offline") })}
	play()
	if l.read().Active != 2 {
		t.Fatal("offline boot failed")
	}
	serve(3, "broken")
	l.update(context.Background(), l.read())
	play()
	if s := l.read(); s.Active != 2 || s.Failed != 3 {
		t.Fatalf("no rollback: %+v", s)
	}
	l.update(context.Background(), l.read())
	if l.read().Pending != 0 {
		t.Fatal("retried failed version")
	}
	serve(4, "v4")
	l.update(context.Background(), l.read())
	play()
	if s := l.read(); s.Active != 4 || s.Backup != 2 {
		t.Fatalf("not recovered: %+v", s)
	}
	must(t, os.WriteFile(filepath.Join(l.version(4), "game", "extra.dll"), nil, 0600))
	play()
	if l.read().Active != 2 {
		t.Fatal("did not reject modified installation")
	}
	history, e := os.ReadFile(l.file("history"))
	must(t, e)
	if !slices.Equal(strings.Fields(string(history)), []string{"play", "play", "playv2", "playv2", "playbroken", "playv2", "playv4", "playv2"}) {
		t.Fatalf("wrong launches: %q", history)
	}
	must(t, l.save(state{Active: 2, Trying: 5}))
	if s := l.read(); s.Active != 2 || s.Trying != 0 || s.Failed != 5 {
		t.Fatal("interrupted trial")
	}
}
