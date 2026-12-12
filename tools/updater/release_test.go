package main

import (
	"encoding/base64"
	"encoding/json"
	"fmt"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

// CI supplies the actual release archive and uses a fresh profile. Test the
// publisher -> launcher boundary without ever replacing the live feed.
func TestPublishedUpdate(t *testing.T) {
	archive := os.Getenv("MAJO_TEST_ARCHIVE")
	if archive == "" {
		t.Skip("requires a packaged release")
	}
	target := platform()
	bin, err := filepath.Abs(os.Getenv("MAJO_TEST_GAME"))
	must(t, err)
	raw, err := os.ReadFile("../../site/release.json")
	must(t, err)
	sig, err := os.ReadFile("../../site/release.sig")
	must(t, err)
	signature, err := base64.StdEncoding.DecodeString(strings.TrimSpace(string(sig)))
	must(t, err)
	data, err := json.Marshal(signedFeed{raw, signature})
	must(t, err)
	r, err := check(data, publicKey(), target)
	must(t, err)
	tmp := t.TempDir()
	root := filepath.Join(tmp, "MajoJourney", "desktop-v1")
	save := filepath.Join(tmp, "save")
	must(t, os.MkdirAll(root, 0700))
	must(t, os.MkdirAll(save, 0700))
	l := launcher{root, bin, target, r.Serial - 1, publicKey(), nil}
	// A normal first journey on the bundled release. The following launch
	// starts the installed export with its own engine and previously saved game.
	launch := func(phase string) {
		t.Helper()
		argv := []string{"--headless", "--log-file", filepath.Join(tmp, phase+".log"), "--", "--smoke=" + phase, "--save-dir=" + save}
		if code := l.launch(argv); code != 0 {
			t.Fatalf("%s exited with %d", phase, code)
		}
		b, e := os.ReadFile(filepath.Join(save, "smoke-"+phase+".json"))
		must(t, e)
		var report struct{ OK bool }
		must(t, json.Unmarshal(b, &report))
		if !report.OK || !l.started() {
			t.Fatalf("%s did not reach the title and confirm the save", phase)
		}
	}
	must(t, os.WriteFile(l.file("disabled"), nil, 0600))
	launch("new")
	must(t, os.Remove(l.file("disabled")))
	l.client = &http.Client{Transport: mock(func(req *http.Request) (*http.Response, error) {
		if req.URL.String() == channel {
			return reply(200, data), nil
		}
		if req.URL.String() != releases+r.Tag+"/majo-"+target+".zip" {
			return nil, fmt.Errorf("wrong URL")
		}
		file, e := os.Open(archive)
		if e != nil {
			return nil, e
		}
		return &http.Response{StatusCode: 200, Body: file, ContentLength: r.Files[target].Bytes}, nil
	})}
	l.update(t.Context(), l.read())
	if l.read().Pending != r.Serial {
		status, _ := os.ReadFile(l.file("status"))
		t.Fatalf("not staged: %s", status)
	}
	launch("load")
	if s := l.read(); s.Active != r.Serial || s.Trying != 0 || s.Pending != 0 {
		t.Fatalf("activation failed: %+v", s)
	}
	t.Log("Bundled game -> signed download -> installed game -> save loaded", target, r.Tag)
}
