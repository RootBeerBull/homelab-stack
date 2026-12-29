# Homelab Portal (`homelab-portal`)

A zero-dependency Node.js + vanilla frontend start page and live operational HUD tailored for the homelab stack.

![Homelab Portal Example Dashboard](../../docs/images/homelab-portal.png)

*Example screenshot rendered with synthetic telemetry (`192.168.10.0/24`, `*.home.example.com`).*

## Features

- **Server-Side Health Probes**: Checks HTTP/HTTPS, TCP, and read-only `game-status` JSON endpoints from the backend (avoiding browser CORS issues), falls back from `HEAD` to `GET` when needed, treats auth-gated endpoints (`401`/`403`) as online, optionally permits self-signed TLS certificates (`ALLOW_SELF_SIGNED=true`), and renders 16-sample heartbeat sparklines.
- **Multi-System Telemetry HUD**: Displays live CPU, memory, disk, and uptime for the Docker host alongside pfSense router metrics (read-only `PORTAL_INFLUX_TOKEN`) and an optional dedicated game-server host (`GAME_HOST_STATUS_URL`) including total active player count.
- **Live Game Server Presence & Play Log**: Cards using `checkType: "game-status"` show the active world name, version, online player count (`0 ONLINE · PAUSED` when idle), live player name chips, last session summary, click-to-copy `host:port` for `udp://` game addresses, and a **PLAY LOG** modal (`/api/games/:serviceId/sessions`) displaying persistent session history and per-player total playtime.
- **Command Omnibox**: Live service filtering plus bang-prefixed web search (`!d`, `!g`, `!gh`, `!yt`) with keyboard navigation (`/`, `Ctrl+K`, arrows, `Enter`).
- **In-Browser Config Editor**: Add, edit, or reorder groups and service cards, switch terminal themes (`Phosphor Green`, `Amber CRT`, `Cyber Cyan`), toggle CRT scanlines, and export/import `config.json`.
- **Direct Dashboard Links**: Each service card can link directly to its matching Grafana dashboard (`/d/...`).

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
