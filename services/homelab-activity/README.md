# Net Activity (`homelab-activity`)

A zero-dependency Node.js 24 + `node:sqlite` service that correlates **Pi-hole DNS queries** and **Suricata EVE L7/flow syslog** into a per-device website and traffic-category visualizer.

![Net Activity Example Dashboard](../../docs/images/homelab-activity.png)

*Example screenshot rendered with synthetic device and traffic data (`192.168.10.0/24`).*

## Architecture

- **Pi-hole Poller**: Periodically authenticates against the Pi-hole v6 API (`http://pihole`) to ingest allowed and blocked DNS queries per client IP.
- **Suricata EVE Syslog Listener (`UDP 5515`)**: Receives Suricata EVE JSON events (`tls`, `http`, `quic`, `flow`, `dhcp`) from pfSense, extracting SNI/HTTP hostnames, byte counters, and DHCP hostname/MAC associations.
- **SQLite Storage (`/app/data/activity.db`)**: Maintains `devices`, `activity_events`, `hourly_rollups`, `category_rules`, and `meta` tables with automatic retention pruning (`RETENTION_DAYS=30`).
- **Categorizer**: Maps domains to human-readable categories (`Streaming`, `Social`, `Cloud/Dev`, `Ads/Telemetry`, etc.) via customizable rules.
- **Unified Bento UI**: Shares the **Carbon · Redline Crimson** design system and theme switcher (**Carbon** dark, **E-Ink Paper** light, and classic palettes) with `homelab-portal`, including theme-reactive SVG charts and native `<dialog>` modals.

## REST API Endpoints

| Endpoint | Method | Description |
| :--- | :--- | :--- |
| `/api/health` | `GET` | Collector status (Pi-hole poller, Suricata listener, SQLite stats) |
| `/api/overview` | `GET` | Aggregate hits, blocked counts, bytes, and top categories (`range=24h\|7d`) |
| `/api/devices` | `GET` | Per-device activity summary (`ip`, `mac`, `hostname`, `hits`, `blocked_hits`, `category_mix`) |
| `/api/devices/:ip` | `GET` / `PATCH` | Single-device breakdown or metadata update (`nickname`, `device_type`) |
| `/api/devices/seed` | `POST` | Bulk-seed device nicknames/types |
| `/api/timeline` | `GET` | Filterable event feed (`ip`, `category`, `source`, `blocked`, `q`, `limit`) |
| `/api/categories` | `GET` | Category distribution summary |
| `/api/rules` | `GET` / `POST` / `DELETE` | Manage domain-to-category matching rules |

## Privacy Note

The live SQLite database (`activity.db`) and device inventory mappings (`known-devices.json`) contain local client IPs, MAC addresses, and browsing history and are strictly excluded via `.gitignore`.
