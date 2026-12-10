#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

NON_INTERACTIVE=0
DATA_DIR=""
CADDYFILE_PATH=""
HTTP_PORT=""
HTTPS_PORT=""
OUT_MANIFEST=""

if [[ ! -f "${SCRIPT_DIR}/advanced.conf" && -f "${SCRIPT_DIR}/advanced.conf.example" ]]; then
  cp "${SCRIPT_DIR}/advanced.conf.example" "${SCRIPT_DIR}/advanced.conf"
fi
if [[ -f "${SCRIPT_DIR}/advanced.conf" ]]; then
  # shellcheck disable=SC1091
  source "${SCRIPT_DIR}/advanced.conf"
fi

usage() {
  cat <<'EOF'
Usage: ./install-parent.sh [OPTIONS]

Configure net-butler for integration with a parent homelab Compose stack.

Options:
  --non-interactive       Use defaults/flags without interactive prompts
  --data-dir PATH         Host path for Caddy /data (certificates & state)
  --caddyfile PATH        Host path to the Caddyfile mounted into /etc/caddy/Caddyfile
  --http-port PORT        Host port mapped to container port 80 (default: 80)
  --https-port PORT       Host port mapped to container port 443 (default: 443)
  --out-manifest PATH     Output path for the generated child manifest
  -h, --help              Show this help message
EOF
}

normalize_path() {
  local p="$1"
  while [[ "$p" != "/" && "$p" == */ ]]; do
    p="${p%/}"
  done
  printf '%s' "$p"
}

validate_port() {
  local name="$1"
  local val="$2"
  if [[ ! "$val" =~ ^[0-9]+$ ]] || (( val < 1 || val > 65535 )); then
    echo "Error: $name must be an integer between 1 and 65535 (got '$val')." >&2
    exit 1
  fi
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --non-interactive)
      NON_INTERACTIVE=1
      shift
      ;;
    --data-dir)
      [[ $# -ge 2 ]] || { echo "Error: --data-dir requires a value." >&2; exit 1; }
      DATA_DIR="$2"
      shift 2
      ;;
    --caddyfile)
      [[ $# -ge 2 ]] || { echo "Error: --caddyfile requires a value." >&2; exit 1; }
      CADDYFILE_PATH="$2"
      shift 2
      ;;
    --http-port)
      [[ $# -ge 2 ]] || { echo "Error: --http-port requires a value." >&2; exit 1; }
      HTTP_PORT="$2"
      shift 2
      ;;
    --https-port)
      [[ $# -ge 2 ]] || { echo "Error: --https-port requires a value." >&2; exit 1; }
      HTTPS_PORT="$2"
      shift 2
      ;;
    --out-manifest)
      [[ $# -ge 2 ]] || { echo "Error: --out-manifest requires a value." >&2; exit 1; }
      OUT_MANIFEST="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Error: Unknown option '$1'." >&2
      usage >&2
      exit 1
      ;;
  esac
done

# Port & data-dir default automatically unless passed via CLI flags

DATA_DIR="${DATA_DIR:-./caddy_data}"
DATA_DIR="$(normalize_path "$DATA_DIR")"
CADDYFILE_PATH="${CADDYFILE_PATH:-./Caddyfile}"
CADDYFILE_PATH="$(normalize_path "$CADDYFILE_PATH")"
HTTP_PORT="${HTTP_PORT:-80}"
HTTPS_PORT="${HTTPS_PORT:-443}"
OUT_MANIFEST="${OUT_MANIFEST:-$SCRIPT_DIR/net-butler.manifest}"

validate_port "HTTP_PORT" "$HTTP_PORT"
validate_port "HTTPS_PORT" "$HTTPS_PORT"

mkdir -p "$DATA_DIR"
mkdir -p "$SCRIPT_DIR/caddy_config"

if [[ ! -f "$CADDYFILE_PATH" ]]; then
  mkdir -p "$(dirname "$CADDYFILE_PATH")"
  if [[ -f "$SCRIPT_DIR/Caddyfile" && "$CADDYFILE_PATH" != "$SCRIPT_DIR/Caddyfile" ]]; then
    cp "$SCRIPT_DIR/Caddyfile" "$CADDYFILE_PATH"
  else
    cat > "$CADDYFILE_PATH" <<'EOF'
{
	admin :2019
}

:80 {
	respond "net-butler Caddy reverse proxy is running" 200
}
EOF
  fi
fi

cat > "$SCRIPT_DIR/.env" <<EOF
HTTP_PORT=${HTTP_PORT}
HTTPS_PORT=${HTTPS_PORT}
CADDY_DATA_DIR="${DATA_DIR}"
CADDYFILE_PATH="${CADDYFILE_PATH}"
EOF

mkdir -p "$(dirname "$OUT_MANIFEST")"
cat > "$OUT_MANIFEST" <<EOF
CHILD_ID=net-butler
CHILD_NAME="Caddy Proxy"
CHILD_GROUP="Network & Security"
CONTAINER_NAME=caddy
ICON=caddy.png
INTERNAL_URL=http://caddy:2019/config/
SETTINGS_PATH=/
SUBDOMAIN=proxy
HOST_PORT=${HTTP_PORT}
WIDGET_TYPE=none
MOUNT_PATHS="${DATA_DIR}"
COMPOSE_FILES="docker-compose.yml:compose.parent.yml"
EOF

docker compose -f "$SCRIPT_DIR/docker-compose.yml" -f "$SCRIPT_DIR/compose.parent.yml" config -q

echo "net-butler parent configuration written to $SCRIPT_DIR/.env and $OUT_MANIFEST"
