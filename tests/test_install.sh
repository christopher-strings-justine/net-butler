#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_DIR"

DATA_DIR="/tmp/netbutler test data/"
EXPECTED_DATA_DIR="/tmp/netbutler test data"
TEST_CADDYFILE="/tmp/netbutler.Caddyfile"
TEST_MANIFEST="/tmp/netbutler.manifest"

ENV_BACKUP=""
CADDYFILE_BACKUP=""
HAD_ENV=0
HAD_CADDYFILE=0

if [[ -f "$REPO_DIR/.env" ]]; then
  HAD_ENV=1
  ENV_BACKUP="$(mktemp /tmp/netbutler_env_backup.XXXXXX)"
  cp "$REPO_DIR/.env" "$ENV_BACKUP"
fi

if [[ -f "$REPO_DIR/Caddyfile" ]]; then
  HAD_CADDYFILE=1
  CADDYFILE_BACKUP="$(mktemp /tmp/netbutler_caddyfile_backup.XXXXXX)"
  cp "$REPO_DIR/Caddyfile" "$CADDYFILE_BACKUP"
fi

cleanup() {
  rm -rf /tmp/netbutler*
  if [[ "$HAD_ENV" -eq 1 && -n "$ENV_BACKUP" ]]; then
    mv -f "$ENV_BACKUP" "$REPO_DIR/.env" 2>/dev/null || true
  else
    rm -f "$REPO_DIR/.env"
  fi
  if [[ "$HAD_CADDYFILE" -eq 1 && -n "$CADDYFILE_BACKUP" ]]; then
    mv -f "$CADDYFILE_BACKUP" "$REPO_DIR/Caddyfile" 2>/dev/null || true
  else
    rm -f "$REPO_DIR/Caddyfile"
  fi
}
trap cleanup EXIT

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

assert_file_exists() {
  local file="$1"
  [[ -f "$file" ]] || fail "Expected file to exist: $file"
}

assert_contains() {
  local file="$1"
  local pattern="$2"
  grep -Fq "$pattern" "$file" || fail "Expected '$pattern' in $file"
}

assert_no_duplicate_keys() {
  local file="$1"
  local total_keys unique_keys
  total_keys="$(grep -E '^[A-Za-z_][A-Za-z0-9_]*=' "$file" | cut -d= -f1 | wc -l)"
  unique_keys="$(grep -E '^[A-Za-z_][A-Za-z0-9_]*=' "$file" | cut -d= -f1 | sort -u | wc -l)"
  [[ "$total_keys" -eq "$unique_keys" ]] || fail "Duplicate keys detected in $file"
}

echo "=== 1. Syntax checks ==="
assert_file_exists "$REPO_DIR/install.sh"
assert_file_exists "$REPO_DIR/install-parent.sh"
bash -n "$REPO_DIR/install.sh"
bash -n "$REPO_DIR/install-parent.sh"
echo "PASS: bash -n syntax checks"

echo "=== 2. Standalone mode test ==="
./install.sh \
  --non-interactive \
  --skip-up \
  --data-dir "$DATA_DIR" \
  --http-port 80 \
  --https-port 443 \
  --upstream "http://host.docker.internal:8096"

assert_file_exists "$REPO_DIR/.env"
assert_file_exists "$REPO_DIR/Caddyfile"
assert_contains "$REPO_DIR/.env" "CADDY_DATA_DIR=\"$EXPECTED_DATA_DIR\""
assert_contains "$REPO_DIR/.env" "HTTP_PORT=80"
assert_contains "$REPO_DIR/.env" "HTTPS_PORT=443"
assert_contains "$REPO_DIR/Caddyfile" "http://host.docker.internal:8096"

if grep -Eq '^version:' "$REPO_DIR/docker-compose.yml"; then
  fail "docker-compose.yml must omit deprecated version:"
fi

docker compose config -q
standalone_cfg="$(docker compose config)"
echo "$standalone_cfg" | grep -Fq "net_butler_net" || fail "Standalone config missing net_butler_net"
echo "$standalone_cfg" | grep -Fq "source: $EXPECTED_DATA_DIR" || fail "Standalone config missing data dir mount source"
echo "$standalone_cfg" | grep -Fq "target: /data" || fail "Standalone config missing /data mount target"
echo "PASS: Standalone mode"

echo "=== 3. Parent mode test ==="
assert_file_exists "$REPO_DIR/compose.parent.yml"
if grep -Eq '^version:' "$REPO_DIR/compose.parent.yml"; then
  fail "compose.parent.yml must omit deprecated version:"
fi

./install-parent.sh \
  --non-interactive \
  --data-dir "$DATA_DIR" \
  --caddyfile "$TEST_CADDYFILE" \
  --http-port 80 \
  --https-port 443 \
  --out-manifest "$TEST_MANIFEST"

assert_file_exists "$REPO_DIR/.env"
assert_file_exists "$TEST_MANIFEST"
assert_contains "$REPO_DIR/.env" "CADDY_DATA_DIR=\"$EXPECTED_DATA_DIR\""
assert_contains "$REPO_DIR/.env" "CADDYFILE_PATH=\"$TEST_CADDYFILE\""
assert_contains "$REPO_DIR/.env" "HTTP_PORT=80"
assert_contains "$REPO_DIR/.env" "HTTPS_PORT=443"

docker compose -f docker-compose.yml -f compose.parent.yml config -q
parent_cfg="$(docker compose -f docker-compose.yml -f compose.parent.yml config)"
echo "$parent_cfg" | grep -Fq "homelab_net" || fail "Parent config missing homelab_net"
echo "$parent_cfg" | grep -Fq "external: true" || fail "Parent config missing external: true for homelab_net"
if echo "$parent_cfg" | grep -Fq "net_butler_net"; then
  fail "Parent config should override net_butler_net with homelab_net"
fi
echo "$parent_cfg" | grep -Fq "source: $EXPECTED_DATA_DIR" || fail "Parent config missing data dir mount source"
echo "$parent_cfg" | grep -Fq "source: $TEST_CADDYFILE" || fail "Parent config missing caddyfile mount source"

for expected_line in \
  'CHILD_ID=net-butler' \
  'CHILD_NAME="Caddy Proxy"' \
  'CHILD_GROUP="Network & Security"' \
  'CONTAINER_NAME=caddy' \
  'ICON=caddy.png' \
  'INTERNAL_URL=http://caddy:2019/config/' \
  'SETTINGS_PATH=/' \
  'SUBDOMAIN=proxy' \
  'HOST_PORT=80' \
  'WIDGET_TYPE=none' \
  "MOUNT_PATHS=\"$EXPECTED_DATA_DIR\"" \
  'COMPOSE_FILES="docker-compose.yml:compose.parent.yml"'
do
  assert_contains "$TEST_MANIFEST" "$expected_line"
done
echo "PASS: Parent mode"

echo "=== 4. Idempotency test ==="
env_run1="$(cat "$REPO_DIR/.env")"
manifest_run1="$(cat "$TEST_MANIFEST")"

./install-parent.sh \
  --non-interactive \
  --data-dir "$DATA_DIR" \
  --caddyfile "$TEST_CADDYFILE" \
  --http-port 80 \
  --https-port 443 \
  --out-manifest "$TEST_MANIFEST"

env_run2="$(cat "$REPO_DIR/.env")"
manifest_run2="$(cat "$TEST_MANIFEST")"

[[ "$env_run1" == "$env_run2" ]] || fail ".env changed across repeated install-parent.sh runs"
[[ "$manifest_run1" == "$manifest_run2" ]] || fail "manifest changed across repeated install-parent.sh runs"
assert_no_duplicate_keys "$REPO_DIR/.env"
assert_no_duplicate_keys "$TEST_MANIFEST"
echo "PASS: Idempotency"

echo "ALL TESTS PASSED"
