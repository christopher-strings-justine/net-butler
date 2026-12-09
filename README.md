# net-butler (Caddy Reverse Proxy)

## What This Repo Is

`net-butler` is an optional **Caddy v2 reverse proxy** with two installation modes:
1. **Standalone mode (`./install.sh`)**: Runs Caddy on an isolated `net_butler_net` Docker bridge network to proxy any local service or domain on its own.
2. **Parent integration mode (`./install-parent.sh`)**: Invoked optionally by [`my-home-server`](https://github.com/christopher-strings-justine/my-home-server) when you want clean subdomain routing (`home.localhost`, `jellyfin.localhost`, `music.localhost`, `pihole.localhost`) over the shared `homelab_net` network. If you skip `net-butler` in `my-home-server`, everything stays on `localhost:<port>`.

Works on Linux from **`bash`, `zsh`, or `fish`** (`#!/usr/bin/env bash`).

---

## How to Install

### Option A: Standalone (Only Caddy)

```sh
git clone https://github.com/christopher-strings-justine/net-butler.git
cd net-butler
./install.sh
```

Or non-interactively:

```sh
./install.sh --non-interactive --data-dir "./caddy_data" --http-port 80 --https-port 443 --domain ":80" --upstream "http://host.docker.internal:8096"
```

### Option B: With `my-home-server` (Optional Reverse Proxy)

Select `Y` at `Include net-butler (Caddy reverse proxy with subdomains)?` when running `my-home-server/install.sh`. For manual parent integration:

```sh
./install-parent.sh --data-dir "./caddy_data" --caddyfile "/path/to/Caddyfile"
docker compose -f docker-compose.yml -f compose.parent.yml up -d
```

---

## What to Enter at Each Prompt

### Standalone Installer (`./install.sh`)

| Prompt | Default | What to Enter |
|---|---|---|
| `Caddy data directory` | `./caddy_data` | Directory to persist TLS certificates and Caddy state (`/data`). |
| `HTTP port` | `80` | Host HTTP port (`80` or an unprivileged port like `8088`). |
| `HTTPS port` | `443` | Host HTTPS port (`443` or `8443`). |
| `Domain or site address` | `:80` | Keep `:80` for local testing, or enter your domain (e.g. `proxy.example.com`) for automatic HTTPS. |
| `Upstream reverse proxy URL` | *(blank)* | Target backend URL (e.g. `http://host.docker.internal:8096`), or leave blank for a `200 OK` health page. |

### Parent Installer (`./install-parent.sh`)

When run by `my-home-server`, `my-home-server` generates the unified `Caddyfile`, so `net-butler` asks only for:

| Prompt | Default | What to Enter |
|---|---|---|
| `Caddy data directory` | `./caddy_data` | Directory for Caddy certificate/state storage. |
| `HTTP port` | `80` | HTTP port exposed by Caddy. |
| `HTTPS port` | `443` | HTTPS port exposed by Caddy. |

---

## Verification

```sh
bash tests/test_install.sh
```
