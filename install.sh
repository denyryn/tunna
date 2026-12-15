#!/usr/bin/env bash
# tunna installer: downloads the release tarball, verifies it, and puts
# everything where systemd expects it. Run as root, e.g.:
#
#   curl -fsSL https://raw.githubusercontent.com/denyryn/tunna/main/install.sh | sudo bash
#   curl -fsSL ... | sudo bash -s -- 0.1.0          # pinned version
#   curl -fsSL ... | sudo TUNNA_BIN_DIR=/opt/tunna/bin bash -s --   # custom paths
#
# Layout (all overridable):
#   binary            -> $TUNNA_BIN_DIR               (default /usr/local/bin)
#   units             -> $TUNNA_UNIT_DIR              (default /etc/systemd/system)
#   route data        -> $TUNNA_STATE_DIR             (default /var/lib/tunna)
#   env (token, etc.) -> $TUNNA_ENV                   (default /etc/tunna/tunna.env)
set -euo pipefail

TUNNA_BIN_DIR=${TUNNA_BIN_DIR:-/usr/local/bin}
TUNNA_UNIT_DIR=${TUNNA_UNIT_DIR:-/etc/systemd/system}
TUNNA_STATE_DIR=${TUNNA_STATE_DIR:-/var/lib/tunna}
TUNNA_ENV=${TUNNA_ENV:-/etc/tunna/tunna.env}
TUNNA_VERSION=${1:-latest}

case "$(id -u)" in
  0) ;;
  *) echo "run me as root: curl -fsSL <url> | sudo bash" >&2; exit 1 ;;
esac

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
cd "$TMP"

# ---- fetch + verify ------------------------------------------------------

if [ "$TUNNA_VERSION" = latest ]; then
  RELEASE="$(curl -fsSL https://api.github.com/repos/denyryn/tunna/releases/latest)" ||
    { echo "could not read the latest release" >&2; exit 1; }
  TUNNA_VERSION="$(printf '%s' "$RELEASE" |
    sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p' | head -1)"
  [ -n "$TUNNA_VERSION" ] || { echo "could not read the latest tag" >&2; exit 1; }
else
  RELEASE="$(curl -fsSL "https://api.github.com/repos/denyryn/tunna/releases/tags/$TUNNA_VERSION")" ||
    { echo "could not read release $TUNNA_VERSION" >&2; exit 1; }
fi

# GitHub publishes a sha256 digest for each release asset. That is the check
# worth trusting: the tunna.sha256 inside the tarball only proves the download
# arrived intact, so anyone who can replace one asset can replace both.
DIGEST="$(printf '%s' "$RELEASE" | tr -d '\n' |
  sed -n 's/.*"name": *"tunna-x86_64-linux\.tar\.gz".*"digest": *"sha256:\([0-9a-f]*\)".*/\1/p')"

echo "tunna $TUNNA_VERSION -> $TUNNA_BIN_DIR, units -> $TUNNA_UNIT_DIR"
curl -fsSL -o t.tar.gz "https://github.com/denyryn/tunna/releases/download/$TUNNA_VERSION/tunna-x86_64-linux.tar.gz"

if [ -n "$DIGEST" ]; then
  [ "$(sha256sum t.tar.gz | cut -d' ' -f1)" = "$DIGEST" ] ||
    { echo "tarball does not match the release asset digest, aborting" >&2; exit 1; }
  echo "tarball matches the release asset digest"
else
  echo "warning: release $TUNNA_VERSION publishes no asset digest;" >&2
  echo "  only the tarball's own checksum can be checked" >&2
fi

tar -xzf t.tar.gz
cd dist

[ "$(cut -d' ' -f1 tunna.sha256)" = "$(sha256sum tunna | cut -d' ' -f1)" ] ||
  { echo "checksum mismatch, aborting" >&2; exit 1; }
echo "checksum ok"

install -Dm755 tunna "$TUNNA_BIN_DIR/tunna"

# ---- helper binaries ----------------------------------------------------

if command -v cloudflared >/dev/null 2>&1; then
  CLOUDFLARED="$(command -v cloudflared)"
else
  echo "cloudflared not found, installing the static binary to $TUNNA_BIN_DIR"
  curl -fsSL -o "$TUNNA_BIN_DIR/cloudflared" \
    https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-amd64
  chmod 755 "$TUNNA_BIN_DIR/cloudflared"
  CLOUDFLARED="$TUNNA_BIN_DIR/cloudflared"
fi

# ---- env file (never overwrite an existing one) -------------------------

mkdir -p "$(dirname "$TUNNA_ENV")" "$TUNNA_STATE_DIR"
if [ ! -e "$TUNNA_ENV" ]; then
  cat > "$TUNNA_ENV" <<'ENV'
# TUNNEL_TOKEN from the Cloudflare dashboard: Zero Trust -> Networks -> Tunnels
TUNNEL_TOKEN=
BASE_DOMAIN=example.com
# LISTEN_PORT=8088
# MANAGER_PORT=8080
# MANAGER_BIND=127.0.0.1
# require this bearer token on the manager API (set it if MANAGER_BIND is not loopback)
# TUNNA_MANAGER_TOKEN=
ENV
  NEEDS_TOKEN=1
elif grep -q '^TUNNEL_TOKEN=..*' "$TUNNA_ENV"; then
  NEEDS_TOKEN=0
else
  NEEDS_TOKEN=1
fi

# ---- units --------------------------------------------------------------

cat > "$TUNNA_UNIT_DIR/tunna.service" <<UNIT
[Unit]
Description=tunna - cloudflare tunnel reverse proxy + route manager
After=network.target

[Service]
EnvironmentFile=$TUNNA_ENV
Environment=DATA_DIR=$TUNNA_STATE_DIR
WorkingDirectory=$TUNNA_STATE_DIR
ExecStart=$TUNNA_BIN_DIR/tunna
Restart=on-failure
RestartSec=2

[Install]
WantedBy=multi-user.target
UNIT

cat > "$TUNNA_UNIT_DIR/tunnel-cloudflared.service" <<UNIT
[Unit]
Description=Cloudflare tunnel connector for tunna
Requires=tunna.service
After=tunna.service

[Service]
EnvironmentFile=$TUNNA_ENV
ExecStart=$CLOUDFLARED tunnel --no-autoupdate run --token \$TUNNEL_TOKEN
Restart=on-failure
RestartSec=2

[Install]
WantedBy=multi-user.target
UNIT

systemctl daemon-reload

echo
if [ "$NEEDS_TOKEN" = 1 ]; then
  echo "tunna $TUNNA_VERSION installed."
  echo "One step left: put your tunnel token in $TUNNA_ENV (TUNNEL_TOKEN=...),"
  echo "then run:  sudo systemctl enable --now tunna.service tunnel-cloudflared.service"
  echo "Open the web UI at http://127.0.0.1:8080 after that."
else
  echo "tunna $TUNNA_VERSION installed and starting."
  systemctl enable tunna.service tunnel-cloudflared.service
  systemctl daemon-reload
  systemctl restart tunna.service tunnel-cloudflared.service
  echo "Web UI: http://127.0.0.1:8080  ·  status: systemctl status tunnel-cloudflared.service"
fi
