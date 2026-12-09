# net-butler

Dockerized Caddy reverse proxy designed for both standalone use and integration into a parent homelab Compose stack.

## Requirements

- Linux host with Docker and Docker Compose v2+ (`docker compose`)
- Bash (`#!/usr/bin/env bash`; works when invoked from `bash`, `zsh`, or `fish`)

## Standalone Usage

Run the interactive installer from the repository root:

```bash
chmod +x install.sh
./install.sh
```

Or run non-interactively:

```bash
./install.sh \
  --non-interactive \
  --data-dir "/srv/caddy/data" \
  --http-port 80 \
  --https-port 443 \
  --domain "proxy.example.com" \
  --upstream "http://host.docker.internal:8096"
```

Pass `--skip-up` to generate `.env` and `Caddyfile` and validate Compose without starting the container.

### Standalone Stack Management

```bash
docker compose up -d
docker compose logs -f caddy
docker compose down
```

## Parent Homelab Stack Integration

Use `install-parent.sh` when integrating `net-butler` into a parent stack that manages the external `homelab_net` network and a shared `Caddyfile`:

```bash
chmod +x install-parent.sh
./install-parent.sh \
  --non-interactive \
  --data-dir "/srv/homelab/caddy_data" \
  --caddyfile "/srv/homelab/Caddyfile" \
  --http-port 80 \
  --https-port 443 \
  --out-manifest "/srv/homelab/manifests/net-butler.manifest"
```

Start with the parent overlay:

```bash
docker compose -f docker-compose.yml -f compose.parent.yml up -d
```

## Configuration

| Variable | Description | Default |
|---|---|---|
| `HTTP_PORT` | Host port mapped to container port `80` | `80` |
| `HTTPS_PORT` | Host port mapped to container port `443` | `443` |
| `CADDY_DATA_DIR` | Host path mounted to `/data` (TLS certs & state) | `./caddy_data` |
| `CADDYFILE_PATH` | Host path mounted read-only to `/etc/caddy/Caddyfile` | `./Caddyfile` |

See `.env.example` for a reference template.

## Verification

Run the syntax, standalone, parent, and idempotency test suite:

```bash
bash tests/test_install.sh
```
