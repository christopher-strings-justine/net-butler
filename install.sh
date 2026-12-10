#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

NON_INTERACTIVE=0
SKIP_UP=0
DATA_DIR=""
HTTP_PORT=""
HTTPS_PORT=""
DOMAIN=""
UPSTREAM=""

if [[ ! -f "${SCRIPT_DIR}/advanced.conf" && -f "${SCRIPT_DIR}/advanced.conf.example" ]]; then
  cp "${SCRIPT_DIR}/advanced.conf.example" "${SCRIPT_DIR}/advanced.conf"
fi
if [[ -f "${SCRIPT_DIR}/advanced.conf" ]]; then
  # shellcheck disable=SC1091
  source "${SCRIPT_DIR}/advanced.conf"
fi

usage() {
  cat <<'EOF'
Usage: ./install.sh [OPTIONS]

Configure and optionally launch the standalone net-butler Caddy reverse proxy.

Options:
  --non-interactive       Use defaults/flags without interactive prompts
  --skip-up               Write config and validate Compose without starting containers
  --data-dir PATH         Host path for Caddy /data (certificates & state)
  --http-port PORT        Host port mapped to container port 80 (default: 80)
  --https-port PORT       Host port mapped to container port 443 (default: 443)
  --domain SITE           Caddy site address or domain (default: :80)
  --upstream URL          Upstream target URL for reverse_proxy (optional)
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
    --skip-up)
      SKIP_UP=1
      shift
      ;;
    --data-dir)
      [[ $# -ge 2 ]] || { echo "Error: --data-dir requires a value." >&2; exit 1; }
      DATA_DIR="$2"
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
    --domain)
      [[ $# -ge 2 ]] || { echo "Error: --domain requires a value." >&2; exit 1; }
      DOMAIN="$2"
      shift 2
      ;;
    --upstream)
      [[ $# -ge 2 ]] || { echo "Error: --upstream requires a value." >&2; exit 1; }
      UPSTREAM="$2"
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

if [[ "$NON_INTERACTIVE" -eq 0 ]]; then
  if [[ -z "$DOMAIN" ]]; then
    read -r -p "Domain or site address [default: :80]: " DOMAIN
  fi
  if [[ -z "$UPSTREAM" ]]; then
    read -r -p "Upstream reverse proxy URL [default: status page]: " UPSTREAM
  fi
fi

DATA_DIR="${DATA_DIR:-./caddy_data}"
DATA_DIR="$(normalize_path "$DATA_DIR")"
HTTP_PORT="${HTTP_PORT:-80}"
HTTPS_PORT="${HTTPS_PORT:-443}"
DOMAIN="${DOMAIN:-:80}"

validate_port "HTTP_PORT" "$HTTP_PORT"
validate_port "HTTPS_PORT" "$HTTPS_PORT"

mkdir -p "$DATA_DIR"
mkdir -p "$SCRIPT_DIR/caddy_config"

cat > "$SCRIPT_DIR/.env" <<EOF
HTTP_PORT=${HTTP_PORT}
HTTPS_PORT=${HTTPS_PORT}
CADDY_DATA_DIR="${DATA_DIR}"
CADDYFILE_PATH="./Caddyfile"
EOF

if [[ -n "$UPSTREAM" ]]; then
  cat > "$SCRIPT_DIR/Caddyfile" <<EOF
{
	admin :2019
}

${DOMAIN} {
	reverse_proxy ${UPSTREAM}
}
EOF
else
  cat > "$SCRIPT_DIR/Caddyfile" <<EOF
{
	admin :2019
}

${DOMAIN} {
	respond "net-butler Caddy reverse proxy is running" 200
}
EOF
fi

docker compose -f "$SCRIPT_DIR/docker-compose.yml" config -q

if [[ "$SKIP_UP" -eq 0 ]]; then
  if ! command -v docker >/dev/null 2>&1; then
    echo "Docker not found. Attempting to install Docker & Docker Compose..."
    if command -v apt-get >/dev/null 2>&1; then
      sudo apt-get update && sudo apt-get install -y docker.io docker-compose-v2 || sudo apt-get install -y docker.io docker-compose-plugin
    elif command -v pacman >/dev/null 2>&1; then
      sudo pacman -Sy --noconfirm docker docker-compose
    elif command -v dnf >/dev/null 2>&1; then
      sudo dnf install -y docker docker-compose-plugin
    elif command -v zypper >/dev/null 2>&1; then
      sudo zypper install -y docker docker-compose
    fi
  fi
  if ! docker info >/dev/null 2>&1 && [[ ! -S /var/run/docker.sock ]]; then
    echo "Docker daemon is not running. Starting docker service..."
    if command -v systemctl >/dev/null 2>&1; then sudo systemctl enable --now docker
    elif command -v service >/dev/null 2>&1; then sudo service docker start; fi
    for _ in 1 2 3 4 5; do [[ -S /var/run/docker.sock ]] && break; sleep 1; done
  fi
  if docker info >/dev/null 2>&1; then
    docker compose -f "$SCRIPT_DIR/docker-compose.yml" up -d
  elif sudo docker info >/dev/null 2>&1; then
    sudo docker compose -f "$SCRIPT_DIR/docker-compose.yml" up -d
  else
    echo "Error: Docker daemon is not reachable at /var/run/docker.sock." >&2
    exit 1
  fi
fi

echo "net-butler standalone configuration written to $SCRIPT_DIR/.env and $SCRIPT_DIR/Caddyfile"
