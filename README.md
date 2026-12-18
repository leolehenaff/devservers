# DevServers

A tiny macOS menu bar app that lists the dev servers running on your machine, with their RAM and CPU usage. Open one in the browser or stop it in one click.

- Finds every `node`, `python`, `bun`, `deno` or `ruby` process listening on a TCP port (Next.js, Vite, uvicorn, `python -m http.server`, ...).
- Shows the project folder, the tool, the port, memory footprint (same figure as Activity Monitor), the part actually resident in RAM, and CPU.
- **↗** opens `http://localhost:<port>`. **✕** stops the server, its child processes and its launcher (`next dev`, `uv run`), with SIGTERM.
- **Stop all** stops every listed server (click twice to confirm).
- Refreshes every 10 seconds and each time you open the panel.

No dependencies: about 250 lines of SwiftUI and Python standard library.

## Requirements

- macOS 13 or later
- Xcode Command Line Tools (`xcode-select --install`), which provide `swiftc` and `/usr/bin/python3`

## Install

```bash
git clone https://github.com/leolehenaff/devservers.git
cd devservers
./build.sh
```

`build.sh` compiles the app into `~/Applications/DevServers.app` and launches it. Run it again after any change.

To start it at login: **System Settings > General > Login Items > +**, then pick `~/Applications/DevServers.app`.

## How it works

- `devservers.py` reads `lsof` (listening ports), `ps` (process tree, CPU) and `top` (memory footprint), and prints the servers as JSON.
- `main.swift` is a SwiftUI `MenuBarExtra` that runs the script and renders the list.

The script is bundled inside the app, so the repo folder can be moved or deleted after the build.

## Limits

- Detection is by process name. A server written in Go, Rust or Java will not show up. Add its name to `DEV` in `devservers.py`.
- RAM turns orange above 1.5 GB and red above 3 GB.
- CPU is the `ps` value, an average over the recent lifetime of the process, not an instant reading.

## License

MIT
