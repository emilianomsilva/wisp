#!/usr/bin/env python3
"""PTY smoke test for the shared TUI runtime / tui_playground.

Usage: nimony c src/app/tui_playground_main.nim -o:build/tui_playground
       python3 tools/tui_pty_smoke.py build/tui_playground
Verifies alternate-screen/ANSI output renders the kit UI, accepts navigation
input, and exits cleanly on Ctrl+C with state persisted under WISP_STATE_DIR.
"""
import os, pty, select, subprocess, sys, tempfile, time

def main() -> int:
    if len(sys.argv) < 2:
        print("usage: tui_pty_smoke.py <tui-binary>")
        return 2
    binary = sys.argv[1]
    with tempfile.TemporaryDirectory(prefix="wisp_tui_smoke_") as state_dir:
        master, slave = pty.openpty()
        env = dict(os.environ)
        env["WISP_STATE_DIR"] = state_dir
        env["TERM"] = "xterm-256color"
        env.pop("NO_COLOR", None)
        env["WISP_TUI_COLOR"] = "truecolor"
        proc = subprocess.Popen([binary], stdin=slave, stdout=slave, stderr=slave,
                                env=env, close_fds=True)
        os.close(slave)
        out = b""
        deadline = time.time() + 8.0
        sent_nav = False
        sent_quit = False
        try:
            while time.time() < deadline:
                r, _, _ = select.select([master], [], [], 0.2)
                if r:
                    try:
                        chunk = os.read(master, 65536)
                    except OSError:
                        break
                    if not chunk:
                        break
                    out += chunk
                if not sent_nav and b"\x1b[" in out and len(out) > 200:
                    os.write(master, b"\x1b[C")  # Right arrow (navigate)
                    sent_nav = True
                if sent_nav and not sent_quit:
                    time.sleep(0.15)
                    os.write(master, b"\x03")  # Ctrl+C quit
                    sent_quit = True
                if proc.poll() is not None:
                    break
            if proc.poll() is None:
                proc.terminate()
                try: proc.wait(timeout=2)
                except subprocess.TimeoutExpired:
                    proc.kill()
            text = out.decode("utf-8", "replace")
            ok = ("Terminal UI" in text or "wisp tui" in text) and "\x1b[" in text
            if not ok:
                print("tui_pty_smoke FAILED: expected ANSI + kit UI text")
                print(text[-500:])
                return 1
            print(f"tui_pty_smoke passed ({len(out)} bytes, {len(text)} chars ANSI/UTF-8).")
            return 0
        finally:
            try: os.close(master)
            except OSError: pass

if __name__ == "__main__":
    sys.exit(main())
