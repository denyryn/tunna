# Changelog

All notable changes to tunna are documented here (Keep a Changelog, semver).

## 0.3.7 - 2026-12-15

### Added

- Docker targets: a route may point at a container on a user-defined network
  (`"target": "docker://shared_net/nafa-backend"`), resolved through the
  Docker Engine API (`DOCKER_SOCK`), so nothing has to be published on the
  host. Opt-in per network with `TUNNA_DOCKER_NETWORKS`. The manager form has
  a `host port` / `docker` toggle for it.
- `TUNNA_MANAGER_TOKEN`: when set, `/api/*` requires `Authorization: Bearer
  <token>`. The page asks for it once, the CLI sends it from the same env.
- Startup warning when the manager is bound off loopback, where the route API
  is unauthenticated by default.
- `tunna --version` / `-V`, and the running version in the manager footer.

### Fixed

- Proxied requests carry their inbound headers again. CORS, `Authorization`
  and `Content-Type` were sanitized and then dropped on the floor.
- Upgrading requests keep `Upgrade: websocket` instead of only `Connection`,
  so Socket.IO/Engine.IO handshakes get their `101 Switching Protocols`.
- The manager page re-syncs the list when a change fails, instead of leaving
  a switch flipped to a state the server never stored.
- The route enable/disable switch threw `cb is not defined` instead of
  patching the route; it now reads the checkbox state from the event.

### Changed

- `install.sh` verifies the tarball against the sha256 digest GitHub publishes
  for the release asset, not just the checksum shipped inside the tarball.
- README step 1 now tells you to add a second public hostname for the manager
  UI (`http://localhost:8080`, or your `MANAGER_PORT`), next to the wildcard
  hostname that points at the proxy.

### Removed

- The `tunna-tray` desktop companion: its crate, release artifact, installer
  step, and docs are gone. The web manager is the only UI.

## 0.3.5 - 2026-11-07

### Fixed

- Starting the server while another instance already holds the ports
  (e.g. the systemd service) now prints a friendly explanation and
  exits instead of panicking with a backtrace.

## 0.3.4 - 2026-11-07

### Added

- Tuna line-art logo across the app: tray icon set redrawn in cream
  (`icon.png`, `32x32.png`, `128x128.png`, `128x128@2x.png`), popup and
  web favicons, and both page header marks (popup mark is now a traced
  `brand.svg`). `icon.png` at the repo root is the source art.

## 0.3.3 - 2026-11-07

### Fixed

- CLI: `on`, `off` and `remove` accept `--port`/`-p <port>`; a bare or
  flagged port finds the route using that port (when unique), else
  `p<port>.<base_domain>`.

## 0.3.2 - 2026-11-07

### Added

- Built-in CLI: `tunna routes`, `expose <port> [host]`, `remove <host>`,
  `on <host>`, `off <host>` — same binary, commands talk to the running
  manager over the API (`TUNNA_MANAGER` env, default
  `http://127.0.0.1:8080`); short hosts resolve against the base domain.
  No arguments still starts the server.

## 0.3.1 - 2026-11-07

### Fixed

- The web manager layout: the expose form is a single row with equal
  control heights and the hostname fills the remaining space, empty
  error toasts no longer render, the header domain is shown once (in the
  wildcard sentence), and route rows use a toggle plus a trash icon.
- The tray popup window is smaller (380x460).

## 0.3.0 - 2026-11-07

### Changed

- The web manager UI and the tray popup are fully remade as an analog
  retro control panel: warm charcoal bezel, cream engraved mono type,
  amber signal with a phosphor-green live state, stamped port chips and
  physical toggles. All-mono typography on both surfaces; identical
  markup wiring, API and `routes.json` schema, no migration.

## 0.2.0 - 2026-11-07

### Added

- One-line install: `install.sh` downloads the release tarball, verifies the
  embedded checksum, installs the binary and `cloudflared`, generates both
  systemd units from your paths, and creates the env file without overwriting
  an existing one.
- `tunna-tray`, a desktop tray companion (in `tray/`): tray icon with menu,
  click toggles a compact popup to read status, toggle, add and remove routes
  through the manager API; close hides it, X-GNOME autostart on install.
  `install.sh` now installs both binaries; releases ship
  `tunna-tray-x86_64-linux.tar.gz` alongside the server tarball (skip the tray
  with `TUNNA_SKIP_TRAY=1`).

### Changed

- The web manager UI (`/` on `127.0.0.1:8080`) is redesigned and aligned with
  the tray popup: same tokens, faces and components. Same API, same
  `routes.json` schema, no migration.

## 0.1.0 - 2026-11-07

Initial release.

- Single Rust binary: host-based reverse proxy on `LISTEN_PORT` and manager
  UI/API on `MANAGER_PORT` — replaces the previous Caddy + Python manager +
  `docker` stack.
- Same `data/routes.json` schema (`{"host", "port", "enabled"}`): existing
  route tables carry over unchanged.
- Manager API matches the Python manager exactly: `GET/POST/PATCH/DELETE
  /api/routes`, same status codes, same error strings, same
  `p{port}.{BASE_DOMAIN}` default hostname.
- Proxy fallback: unknown host → `404 no tunnel route for this host`,
  dead backend → `502`.
- WebSocket upgrades (HTTP/1.1, bidirectional pipe).
- Web UI embedded in the binary (`include_str!`).
- systemd units included: `tunna.service`, `tunnel-cloudflared.service`
  (cloudflared connector, token from `.env`.
