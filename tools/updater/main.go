// Majo desktop launcher. The installation is read-only. The child process is
// the standard exported Godot game. No services, admin rights or shell scripts.
package main

import (
	"context"
	"crypto/ed25519"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strconv"
	"strings"
	"time"
)

type state struct {
	Active, Backup, Pending, Trying, Failed int
}
type launcher struct {
	root, bundled, target string
	build                 int
	key                   ed25519.PublicKey
	client                *http.Client
}

func (l launcher) file(name string) string   { return filepath.Join(l.root, name) }
func (l launcher) version(serial int) string { return l.file(fmt.Sprintf("build-%d", serial)) }
func (l launcher) disabled() bool            { _, err := os.Stat(l.file("disabled")); return !os.IsNotExist(err) }
func write(path string, data []byte) error {
	f, err := os.CreateTemp(filepath.Dir(path), ".writing-")
	if err != nil {
		return err
	}
	defer os.Remove(f.Name())
	_, err = f.Write(data)
	if e := f.Close(); err == nil {
		err = e
	}
	if err != nil {
		return err
	}
	return os.Rename(f.Name(), path)
}
func (l launcher) report(text string) { _ = write(l.file("status"), []byte(text)) }
func (l launcher) save(s state) error { b, _ := json.Marshal(s); return write(l.file("state.json"), b) }
func (l launcher) read() state {
	var s state
	b, err := os.ReadFile(l.file("state.json"))
	if err != nil || json.Unmarshal(b, &s) != nil {
		return state{}
	}
	// If the launcher itself was terminated while testing an update, never
	// assume it worked. Do not loop on the same build after a failed startup.
	if s.Trying > 0 {
		s.Failed = max(s.Failed, s.Trying)
		s.Trying = 0
	}
	if s.Active <= l.build {
		s.Active = 0
		s.Backup = 0
	}
	if s.Pending <= max(l.build, s.Active, s.Failed) {
		s.Pending = 0
	}
	return s
}
func (l launcher) installed(n int) (string, error) {
	if n <= l.build {
		return l.bundled, nil
	}
	dir := l.version(n)
	data, err := os.ReadFile(filepath.Join(dir, "manifest"))
	if err != nil {
		return "", err
	}
	r, err := check(data, l.key, l.target)
	if err != nil || r.Serial != n {
		return "", invalid
	}
	game := filepath.Join(dir, "game")
	if err = verifyTree(game, r.Files[l.target]); err != nil {
		return "", err
	}
	return executable(game, l.target)
}

// Only remove obsolete, launcher-owned build directories and partial archives.
// This folder never contains game saves or the original installation.
func (l launcher) clean(s state) {
	entries, _ := os.ReadDir(l.root)
	for _, entry := range entries {
		name := entry.Name()
		if strings.HasPrefix(name, "stage-") && entry.IsDir() {
			os.RemoveAll(l.file(name))
			continue
		}
		n, err := strconv.Atoi(strings.TrimPrefix(name, "build-"))
		if err == nil && n > 0 && l.version(n) == l.file(name) && n != s.Active && n != s.Backup && n != s.Pending && n != s.Trying {
			os.RemoveAll(l.version(n))
		}
	}
}

func (l launcher) stage(ctx context.Context, floor int) (int, error) {
	l.report("checking")
	data, err := latest(ctx, l.client)
	if err != nil {
		return 0, fmt.Errorf("offline: %w", err)
	}
	r, err := check(data, l.key, l.target)
	if err != nil {
		return 0, err
	}
	if r.Serial <= floor {
		return 0, nil
	}
	item := r.Files[l.target]
	name := item.SHA256 + ".part"
	entries, _ := os.ReadDir(l.root)
	for _, e := range entries {
		if old, ok := strings.CutSuffix(e.Name(), ".part"); ok && digest(old) && e.Name() != name {
			os.Remove(l.file(e.Name()))
		}
	}
	archive := l.file(name)
	address := releases + r.Tag + "/majo-" + l.target + ".zip"
	if err = download(ctx, l.client, address, archive, item, l.report); err != nil {
		return 0, err
	}
	l.report("downloading 100")
	dir, err := os.MkdirTemp(l.root, "stage-")
	if err != nil {
		return 0, err
	}
	defer os.RemoveAll(dir)
	if err = extract(ctx, archive, filepath.Join(dir, "game"), l.target, item); err != nil {
		return 0, err
	}
	if err = os.WriteFile(filepath.Join(dir, "manifest"), data, 0600); err != nil {
		return 0, err
	}
	if err = ctx.Err(); err != nil {
		return 0, err
	}
	if err = os.Rename(dir, l.version(r.Serial)); err != nil {
		return 0, err
	}
	os.Remove(archive)
	return r.Serial, nil
}

func (l launcher) update(ctx context.Context, s state) {
	floor := max(s.Active, s.Failed, l.build)
	if s.Failed > max(s.Active, l.build) {
		l.report("fallback")
	}
	n, err := l.stage(ctx, floor)
	if ctx.Err() != nil {
		return
	}
	switch {
	case errors.Is(err, invalid):
		l.report("rejected")
	case err != nil && strings.HasPrefix(err.Error(), "offline:"):
		l.report("offline")
	case err != nil:
		l.report("retry")
	case n > floor:
		s.Pending = n
		if l.save(s) != nil {
			l.report("retry")
			return
		}
		l.report("ready")
	case s.Failed > max(s.Active, l.build):
		l.report("fallback")
	default:
		l.report("current")
	}
}
func (l launcher) started() bool {
	b, err := os.ReadFile(l.file("started"))
	return err == nil && string(b) == "ready"
}
func (l launcher) start(binary string, args []string) (*exec.Cmd, error) {
	cmd := exec.Command(binary, args...)
	cmd.Dir = filepath.Dir(binary)
	cmd.Env = append(os.Environ(), "MAJO_UPDATE_HOME="+l.root)
	cmd.Stdout, cmd.Stderr = os.Stdout, os.Stderr
	return cmd, cmd.Start()
}
func (l launcher) launch(args []string) int {
	s := l.read()
	if err := l.save(s); err != nil {
		return plain(l.bundled, args)
	}
	l.clean(s)
	for {
		n := s.Active
		if s.Pending > 0 && !l.disabled() {
			n = s.Pending
			s.Trying = n
			s.Pending = 0
			if err := l.save(s); err != nil {
				return plain(l.bundled, args)
			}
		}
		_ = os.Remove(l.file("started"))
		l.report("checking")
		binary, err := l.installed(n)
		var cmd *exec.Cmd
		if err == nil {
			cmd, err = l.start(binary, args)
		}
		if err == nil {
			done := make(chan error, 1)
			go func() { done <- cmd.Wait() }()
			ticker := time.NewTicker(250 * time.Millisecond)
			var stop context.CancelFunc
			var finished chan struct{}
			confirmed := false
			checked := false
			// Only the game can confirm readiness, after the world has loaded.
			confirm := func() {
				if confirmed || !l.started() {
					return
				}
				if s.Trying > 0 {
					next := s
					next.Backup, next.Active, next.Trying = s.Active, s.Trying, 0
					if l.save(next) != nil {
						return
					}
					s = next
				}
				confirmed = true
			}
		wait:
			for {
				select {
				case err = <-done:
					confirm()
					break wait
				case <-ticker.C:
					confirm()
					if !confirmed {
						continue
					}
					if l.disabled() {
						if stop != nil {
							stop()
							<-finished
							stop = nil
							s = l.read()
						}
						checked = false
						continue
					}
					if !checked {
						checked = true
						if s.Pending > 0 {
							l.report("ready")
							continue
						}
						ctx, cancel := context.WithCancel(context.Background())
						stop = cancel
						finished = make(chan struct{})
						go func(snapshot state) { defer close(finished); l.update(ctx, snapshot) }(s)
					}
				}
			}
			ticker.Stop()
			if stop != nil {
				stop()
				<-finished
			}
			if confirmed || n <= l.build {
				return exitCode(err)
			}
			if err == nil { // Player closed the loading screen. Leave the last good build untouched.
				if s.Trying > 0 {
					s.Pending = s.Trying
					s.Trying = 0
					_ = l.save(s)
				}
				return 0
			}
		}
		if n <= l.build {
			return exitCode(err)
		}
		s.Failed = max(s.Failed, n)
		if s.Trying == n {
			s.Trying = 0
		} else {
			s.Active = s.Backup
			s.Backup = 0
		}
		if l.save(s) != nil {
			return plain(l.bundled, args)
		}
		l.report("fallback")
	}
}
func exitCode(err error) int {
	if err == nil {
		return 0
	}
	var ex *exec.ExitError
	if errors.As(err, &ex) {
		return ex.ExitCode()
	}
	fmt.Fprintln(os.Stderr, err)
	return 1
}
func plain(binary string, args []string) int {
	cmd := exec.Command(binary, args...)
	cmd.Dir = filepath.Dir(binary)
	cmd.Stdout, cmd.Stderr = os.Stdout, os.Stderr
	cmd.Env = append(os.Environ(), "MAJO_UPDATE_HOME=")
	return exitCode(cmd.Run())
}
func run() int {
	path, err := os.Executable()
	if err != nil {
		return 1
	}
	dir := filepath.Join(filepath.Dir(path), "game")
	if platform() == "macos" {
		dir = filepath.Join(filepath.Dir(path), "..", "Helpers")
	}
	bundled, err := executable(dir, platform())
	if err != nil {
		return exitCode(err)
	}
	args := os.Args[1:]
	for _, a := range args {
		if a == "--headless" || a == "--offscreen" || a == "--no-update" {
			return plain(bundled, args)
		}
	}
	root, err := os.UserConfigDir()
	if runtime.GOOS == "windows" {
		root, err = os.UserCacheDir()
	}
	if err != nil {
		return plain(bundled, args)
	}
	root = filepath.Join(root, "MajoJourney", "desktop-v1")
	if os.MkdirAll(root, 0700) != nil {
		return plain(bundled, args)
	}
	unlock, err := lock(filepath.Join(root, "launch.lock"))
	if err != nil {
		return exitCode(err)
	}
	defer unlock()
	build, err := strconv.Atoi(strings.TrimSpace(embeddedBuild))
	if err != nil || build < 1 {
		return 1
	}
	l := launcher{root, bundled, platform(), build, publicKey(), httpClient()}
	return l.launch(args)
}
func main() { os.Exit(run()) }
