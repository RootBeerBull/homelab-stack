# Homelab Portal (`homelab-portal`)

A zero-dependency Node.js + vanilla frontend start page using a unified **Carbon · Redline Crimson** Bento design system (with dark Carbon and light E-Ink Paper variants) tailored for the homelab stack.

![Homelab Portal Example Dashboard](../../docs/images/homelab-portal.png)

*Example screenshot rendered with synthetic telemetry (`192.168.10.0/24`, `192.168.20.0/24`, `192.168.30.0/24`, `*.home.example.com`) with the interactive Network Topology card expanded.*

## Features

- **Simplified Bento Layout**: Top Bento row combining Status + Omnibox search, a compact 3-node Infrastructure Matrix (`docker-host`, `pfSense`, `game-host`), and a dedicated Game Server Spotlight tile, above quiet 4-column service cards with hover-revealed secondary links (`Grafana`, `Direct`) and a collapsible **Direct LAN & Ingress** tray.
- **Expandable Live Network Topology**: Collapsed-by-default interactive SVG diagram (`VLAN 1`, `VLAN 20`, `VLAN 30`, and `Tailscale Node Sharing`) showing live host status dots, click-to-inspect VLAN/port details, and theme-matched SVG styling.
- **Server-Side Health Probes**: Checks HTTP/HTTPS, TCP, and read-only `game-status` JSON endpoints from the backend (avoiding browser CORS issues), falls back from `HEAD` to `GET` when needed, treats auth-gated endpoints (`401`/`403`) as online, and optionally permits self-signed TLS certificates (`ALLOW_SELF_SIGNED=true`).
- **Live Game Server Presence & Play Log**: Cards using `checkType: "game-status"` showcase the active world, online player count (`Paused` when idle), live player chips, last session summary, one-click address copy, and a **Play Log** modal (`/api/games/:serviceId/sessions`) displaying persistent session history and per-player total playtime.
- **Command Omnibox & Native Modals**: Live service filtering plus bang-prefixed web search (`!d`, `!g`, `!gh`, `!yt`), keyboard navigation (`/`, `Ctrl+K`, arrows, `Enter`, `E`, `R`, `+`, `,`), and native `<dialog closedby="any">` modals.
- **In-Browser Config Editor & Themes**: Add, edit, or reorder groups and service cards, switch across **Carbon (Dark)** (`Redline Crimson` default, `Volt Lime`, `Signal Orange`, `Performance Blue`), **E-Ink Paper (Light)** (`Terracotta`, `Cobalt Ink`, `Vermilion Stamp`), and classic themes, toggle optional scanlines, and export/import `config.json`.

## Sanitized Default Config

See [default-config.example.json](./default-config.example.json) for a ready-to-adapt portal configuration mapped to `*.home.example.com` and `192.168.10.x`.

## Environment Variables

| Variable | Example | Description |
| :--- | :--- | :--- |
| `PORT` | `3080` | HTTP listen port |
| `HOST_NAME` | `docker-host` | Label shown on the Docker host telemetry card |
| `HOST_IP` | `192.168.10.10` | Docker host IP displayed in the HUD |
| `DISK_PATH` | `/app/data` | Mounted path used for disk capacity reporting |
| `ALLOW_SELF_SIGNED` | `true` | Allow self-signed certs during HTTPS health checks |
| `PROBE_TIMEOUT_MS` | `3500` | Per-endpoint probe timeout (ms) |
| `INFLUX_URL` | `http://influxdb:8086` | Internal InfluxDB v2 URL |
| `INFLUX_ORG` | `homelab` | InfluxDB organization |
| `INFLUX_BUCKET` | `pfsense` | Bucket containing pfSense Telegraf measurements |
| `INFLUX_TOKEN` | `${PORTAL_INFLUX_TOKEN}` | Read-only InfluxDB token |
| `PFSENSE_LABEL` | `pfSense` | Label shown on the firewall telemetry card |
| `PFSENSE_IP` | `192.168.10.1` | Firewall LAN IP |
| `GAME_HOST_STATUS_URL` | `http://192.168.30.10:8090/status` | Optional read-only game host telemetry & player count JSON endpoint |
| `GAME_HOST_LABEL` | `game-host` | Label shown on the game host telemetry card |
| `GAME_HOST_IP` | `192.168.30.10` | Game host VLAN IP displayed in the HUD |
