# Barad for Omarchy

Monitor and drive your [Barad](https://barad.io) cloud coding-agent sessions directly from the Omarchy bar (Omarchy 4.5 / 4.6+).

## Features

- **Live bar indicator** — Crisp vector Barad monolith mark that adapts to dark, light, vertical, and transparent bars, with an active count badge when agents are running or waiting for sign-in.
- **Native themed popup panel** — Lists sessions sorted by live activity (`RUNNING`, `SIGN-IN`, `WAKING`, `ERROR`, `UNREAD`, `IDLE`, `SAVING`, `ASLEEP`) with real harness marks, project, model, context usage, and credits balance.
- **One-click / keyboard actions** — Attach to any session's TUI (`barad <id>`), open an interactive VM shell (`barad shell`), forward dev-server ports (`barad tunnel`), wake or stop workspace VMs, or jump to the web app.
- **Native desktop notifications** — Optional clickable Omarchy notifications (`omarchy-notification-send`) when a cloud agent finishes a turn or blocks on harness authentication — clicking the toast attaches straight to the session.
- **Zero stored secrets** — Delegates all authentication and API calls to the signed-in `barad` CLI.

## Dependencies

- **Omarchy 4.5 / 4.6+** (`omarchy-shell` / Quickshell)
- **[Barad CLI](https://github.com/barad-io/barad)** (`barad` in `PATH`)
  - Arch / Omarchy (AUR): `yay -S barad-bin` (or `omarchy-pkg-aur-add barad-bin`)
  - Signed binaries: [GitHub Releases](https://github.com/barad-io/barad/releases/latest)
  - Or via Go: `go install github.com/barad-io/barad/cmd/barad@latest`
  - Sign in once with `barad login`
- Native Omarchy notifications (`omarchy-notification-send`, preinstalled on Omarchy) for turn-completion alerts.

No `sudo` or `pkexec` is required.

## Install

```bash
omarchy plugin add https://github.com/barad-io/barad-omarchy --enable
```

## Usage

- **Left-click** bar icon (or press `SUPER + CTRL + 1..9` for its right-section slot) to toggle the panel.
- **Right-click** bar icon to force-refresh sessions and credits.
- **Middle-click** bar icon to open `barad` in your terminal.
- **Optional dedicated hotkey** in `~/.config/hypr/bindings.lua`:
  ```lua
  o.bind("SUPER + ALT + B", "Barad", { panel = "io.barad.omarchy" })
  ```

### Keyboard shortcuts inside the panel

| Key | Action |
|---|---|
| `↑` / `↓` or `j` / `k` | Navigate sessions |
| `Enter` | Attach to selected session in terminal (`barad <session>`) |
| `s` | Open interactive shell in workspace VM (`barad shell <session>`) |
| `t` | Forward loopback port(s) locally (`barad tunnel <session> <port>`) |
| `w` | Open selected session in the web app |
| `n` | Open Barad picker / start a new session |
| `m` | Mark all unread sessions read (`barad sessions read --all`) |
| `/` | Filter sessions by title, project, harness, model, or state |
| `r` | Refresh now |
| `Tab` / `Shift+Tab` | Switch to adjacent Omarchy bar panels |
| `Esc` | Close tunnel prompt or panel |

## Settings

Configure per-widget settings via Omarchy Bar settings or `shell.json`:

- `refreshIntervalSec` (default `20`): Background polling interval in seconds while idle (polls every `4s` while open or while an agent is running).
- `showCount` (default `true`): Show active running/auth count beside the icon on horizontal bars.
- `notifyOnComplete` (default `true`): Send a desktop notification when a running session finishes or requires sign-in.
- `baradBinary` (default `""`): Optional explicit path to the `barad` binary.
- `webBaseUrl` (default `"https://app.barad.io"`): Web app base URL.

## Remove

```bash
omarchy plugin remove io.barad.omarchy
```

## License

MIT — see [LICENSE](LICENSE).
