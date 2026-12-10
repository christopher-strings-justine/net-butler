#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
DRY_RUN=0
[[ "${1:-}" == "--dry-run" ]] && DRY_RUN=1
if [[ "$DRY_RUN" -eq 1 ]]; then
  echo "DRY_RUN: docker compose -f ${SCRIPT_DIR}/docker-compose.yml down"
  exit 0
fi
docker compose -f "${SCRIPT_DIR}/docker-compose.yml" down
echo "Uninstalled net-butler (Caddy)."
