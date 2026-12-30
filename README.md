# Self-Hosted Homelab Stack (Sanitized Public Reference)

A hardened, Docker-first homelab architecture combining **pfSense**, **Suricata 7 IDS**, **Pi-hole**, **InfluxDB 2**, **Grafana**, **Home Assistant**, **Matter Server**, **Caddy (Cloudflare DNS-01 TLS)**, an isolated **Game Server Host** exposed exclusively over **Tailscale Node Sharing**, custom observability apps, and automated **Discord alerting**—without opening a single inbound WAN port.

> **Note:** All IP addresses, VLAN IDs, domains, hostnames, and credentials in this repository are sanitized example values (`192.168.10.0/24`, `192.168.20.0/24`, `192.168.30.0/24`, `*.home.example.com`). See [Sanitization & Security Notes](#sanitization--security-notes) and [SECURITY_CHECKLIST.md](./SECURITY_CHECKLIST.md).

## Architecture Overview

![Homelab Architecture Overview](./docs/images/architecture-overview.png)

<details>
<summary>View Mermaid diagram source</summary>

```mermaid
flowchart TB
    WAN["Internet / WAN"] --> PFS["pfSense Router & Firewall (192.168.10.1)"]
    PFS -->|"VLAN 1 Trunk + VLAN 20 (WORK) + VLAN 30 (GAMES)"| SW["Managed 5-Port Gigabit Switch (192.168.10.2)"]
    SW -->|"VLAN 1 (Port 1)"| USW["Unmanaged 8-Port Gigabit Switch"]
    USW -->|"LAN 192.168.10.0/24"| HOST["Docker Host (192.168.10.10)"]
    USW --> AP["Wi-Fi Mesh APs (192.168.10.21-23)"]
    SW -->|"VLAN 20 Isolated (192.168.20.0/24)"| WORK["Isolated Work Devices"]
    SW -->|"VLAN 30 Isolated (192.168.30.0/24)"| GAMES["Game Server Host (192.168.30.10)"]

    subgraph GAMEHOST["Game Server Host (VLAN 30 · 192.168.30.10)"]
        VALHEIM["Valheim Server (UDP 2456-2457)"]
        GSTATUS["game-status API (TCP 8090, RO)"]
        TS["Tailscale Node Sharing (tag:game-host)"]
    end

    GAMES --- GAMEHOST
    TS -.->|"UDP 2456-2457 only"| FRIENDS["External Friends (Own Tailnets)"]

    PFS -->|"EVE Alert Syslog (UDP 5514)"| FWD["suricata-discord-forwarder"]
    PFS -->|"EVE L7/Flow Syslog (UDP 5515)"| ACT["homelab-activity (Net Activity)"]
    PFS -->|"Telegraf Metrics"| INFLUX["InfluxDB 2.7"]

    subgraph DOCKER["Docker Host Stack (192.168.10.10)"]
        CADDY["Caddy Wildcard TLS Proxy (80/443)"]
        PIHOLE["Pi-hole DNS Sinkhole (53)"]
        PSTATS["pihole-stats (60s Poller)"]
        INFLUX
        GRAFANA["Grafana Dashboards (3000)"]
        HA["Home Assistant (8123, host net)"]
        MATTER["Matter Server (5580, host net)"]
        PORTAL["homelab-portal HUD (3080)"]
        ACT
        FWD
    end

    PIHOLE -->|"*.home.example.com -> 192.168.10.10"| CADDY
    PSTATS --> INFLUX
    HA --> INFLUX
    INFLUX --> GRAFANA
    INFLUX -->|"Read-only token"| PORTAL
    PORTAL -->|"Pull-only RO status (TCP 8090)"| GSTATUS
    PIHOLE --> ACT
    PIHOLE -->|"Client DNS context"| FWD
    FWD -->|"Enriched embeds"| DISCORD["Discord Channel (Webhooks)"]
```

</details>

## Service Matrix

| Service | Container / Host | Ports | Role |
| :--- | :--- | :--- | :--- |
| **pfSense** | `192.168.10.1` (Router) | `80` (behind Caddy) | Routing, DHCP, VLAN 20 isolation, Telegraf metrics, Suricata 7 IDS |
| **Suricata 7** | pfSense LAN interface | Syslog UDP `5514` / `5515` | IDS alerts (ET Open, Feodo, SSLBL, JA3) & EVE L7/flow streaming |
| **Pi-hole** | `pihole` | `53/tcp+udp`, `8080/tcp` | Network DNS sinkhole + `*.home.example.com` wildcard local resolver |
| **Pi-hole Stats** | `pihole-stats` | Internal | Python 3.13 poller copying Pi-hole v6 summary & top blocks to InfluxDB |
| **Caddy** | `caddy` | `80`, `443/tcp+udp` | Custom `xcaddy` build with Cloudflare DNS-01 wildcard Let's Encrypt TLS |
| **InfluxDB 2** | `influxdb` | `8086/tcp` | Time-series database (`homelab` org; `pfsense` and `hass` buckets) |
| **Grafana** | `grafana` | `3000/tcp` | Flux dashboards for pfSense, Suricata IDS, Pi-hole DNS, and Home Assistant |
| **Home Assistant** | `homeassistant` | `8123/tcp` (`host`) | Local smart-home automation streaming entity states to InfluxDB |
| **Matter Server** | `matter-server` | `5580/tcp` (`host`) | Local Matter controller backing Home Assistant (`ws://127.0.0.1:5580/ws`) |
| **Suricata Forwarder** | `suricata-discord-forwarder` | `5514/udp` | Alert dedup, Pi-hole/Net Activity + OSINT enrichment -> Discord embeds |
| **Homelab Portal** | `homelab-portal` | `3080/tcp` | Carbon · Redline Crimson Bento homepage with live probes, 3-node telemetry matrix, game-server spotlight & expandable live network topology |
| **Net Activity** | `homelab-activity` | `3090/tcp`, `5515/udp` | Per-device website & traffic category visualizer (Pi-hole + Suricata EVE) |
| **Game Server Host** | `game-host` (`192.168.30.10`) | `2456-2457/udp`, `8090/tcp` (LAN RO) | Dedicated VLAN 30 Docker host running Valheim behind Tailscale Node Sharing (`tag:game-host`) |

## Screenshots (Sanitized Examples)

> Rendered locally from synthetic demo data (`192.168.10.0/24`, `192.168.20.0/24`, `192.168.30.0/24`, `*.home.example.com`) using the unified **Carbon · Redline Crimson** Bento theme—no live host telemetry, MAC addresses, or real browsing history is shown.

### Homelab Portal (`homelab-portal`) — with Expanded Network Topology
![Homelab Portal Example Dashboard](./docs/images/homelab-portal.png)

### Net Activity (`homelab-activity`)
![Net Activity Example Dashboard](./docs/images/homelab-activity.png)

## Repository Structure

```text
.
├── .githooks/
│   └── pre-commit                     # Git pre-commit secret-scan hook
├── .env.example                       # Sanitized environment template for core stack
├── .gitignore                         # Blocks .env, secrets, DB volumes, backups, logs
├── SECURITY_CHECKLIST.md              # Scrubbing & two-repo workflow verification guide
├── docker-compose.yml                 # Hardened core stack (log rotation, memory caps, healthchecks)
├── caddy/
│   ├── Caddyfile.example              # Wildcard *.home.example.com Cloudflare DNS-01 reverse proxy
│   └── Dockerfile                     # Multi-stage xcaddy build with caddy-dns/cloudflare
├── homeassistant/
│   └── configuration.yaml.example     # Trusted proxy + InfluxDB v2 integration snippet
├── docs/
│   ├── images/
│   │   ├── architecture-overview.png  # Carbon · Redline Crimson architecture overview diagram
│   │   ├── homelab-activity.png       # Sanitized example Net Activity screenshot
│   │   └── homelab-portal.png         # Sanitized example Homelab Portal screenshot
│   ├── architecture.md                # VLANs, internal TLS, observability & hardening baseline
│   ├── pfsense-suricata.md            # Suricata tuning, dual EVE syslog, VLAN 20 firewall rules
│   └── discord-alerting.md            # Real-time IDS embeds & scheduled health digest workflow
├── scripts/
│   ├── backup.sh                      # Snapshot backup script with InfluxDB stop/start trap
│   ├── install-hooks.ps1              # Enables .githooks/pre-commit and runs initial scan
│   ├── pihole_stats.py                # Pi-hole v6 API -> InfluxDB 2 collector
│   ├── secret-scan.ps1                # Automated secret, webhook, IP, MAC & path scanner
│   └── send-discord-alert.ps1         # PowerShell Discord webhook embed notifier
└── services/
    ├── game-host/
    │   ├── .env.example               # Sanitized Valheim server password template
    │   ├── README.md                  # VLAN 30 game host & game-status API overview
    │   ├── docker-compose.yml         # Hardened Valheim dedicated server compose
    │   └── tailscale-policy.example.hujson # Default-deny tag:game-host Node Sharing policy
    ├── homelab-activity/README.md     # Net Activity architecture & REST API reference
    ├── homelab-portal/
    │   ├── README.md                  # Homelab Portal HUD & probe configuration
    │   └── default-config.example.json
    └── suricata-discord-forwarder/
        ├── .env.example               # Sanitized webhook & OSINT API key template
        ├── README.md                  # Forwarder architecture & enrichment flow
        └── docker-compose.yml         # Standalone compose connected to homelab_default
```

## Quick Start

1. **Clone and enable pre-commit secret scanning first:**

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\install-hooks.ps1
```

2. **Create local config files from templates** (both `.env` and `caddy/Caddyfile` are gitignored):

```bash
cp .env.example .env
cp caddy/Caddyfile.example caddy/Caddyfile
cp homeassistant/configuration.yaml.example homeassistant/config/configuration.yaml
```

3. **Populate `.env`** with strong generated passwords, a scoped Cloudflare DNS-01 API token, and your local domain/IPs.
4. **Launch the core stack** (assuming custom app sources are placed in `./services/homelab-portal` and `./services/homelab-activity`, or comment out those two services if running only upstream images):

```bash
docker compose up -d
```

5. **Optionally start the Suricata Discord forwarder:**

```bash
cd services/suricata-discord-forwarder
cp .env.example .env
docker compose up -d --build
```

## Discord Alerting & Backups

- **Alerting**: Real-time Suricata IDS alerts arrive over `UDP 5514`, are enriched with Pi-hole DNS context and zero-key OSINT (Spamhaus DROP/ASN-DROP, Shodan InternetDB, IP Geo/ASN, RDAP), and post to Discord. Scheduled operational checks use [`scripts/send-discord-alert.ps1`](./scripts/send-discord-alert.ps1). See [docs/discord-alerting.md](./docs/discord-alerting.md).
- **Backups**: [`scripts/backup.sh`](./scripts/backup.sh) pauses `influxdb` briefly via an `EXIT` trap for a consistent archive, tars persistent service directories into `./backups/<timestamp>/` with `700`/`600` permissions, and retains the 7 most recent snapshots. Replicate `./backups/`, game-server worlds, and firewall configs offsite using encrypted archives with GFS retention (e.g., 7 daily + 6 monthly on a 30-day cadence).

## Sanitization & Security Notes

Before publishing, every environment-specific or sensitive artifact was scrubbed or excluded:

- **Credentials & Endpoints**: All passwords, InfluxDB admin/scoped tokens, Grafana credentials, Cloudflare API tokens, Discord webhook URLs, Discord user/channel IDs, and optional OSINT API keys were replaced with `CHANGE_ME_...` / `YOUR_...` placeholders or `${VAR}` interpolation.
- **Networking & Domains**: Real private subnets, VLAN IDs, switch/AP serial numbers, Wi-Fi SSIDs, and personal domains were replaced with RFC 1918 documentation ranges (`192.168.10.0/24`, `192.168.20.0/24`) and `*.home.example.com`.
- **Personal Devices & State**: LAN device inventories, MAC addresses, `known-devices.json`, SQLite activity databases, Home Assistant `.storage/`, and pfSense `config.xml` backups are omitted and blocked by [`.gitignore`](./.gitignore).
- **Automated Guardrail**: [`.githooks/pre-commit`](./.githooks/pre-commit) runs [`scripts/secret-scan.ps1`](./scripts/secret-scan.ps1) on staged files to block accidental commits of live webhooks, snowflakes, private keys, hardcoded passwords, non-example private IPs, MACs, emails, or real host usernames.
