# Architecture & Network Topology

This document describes the network layout, internal TLS reverse-proxy pattern, telemetry pipeline, and container hardening baseline used in this homelab.

> All IP subnets, VLAN IDs, hostnames, and domains below use sanitized example values (`192.168.10.0/24`, `192.168.20.0/24`, `*.home.example.com`).

## 1. Network Segmentation & Hardware Layout

| Component | Example IP | Role |
| :--- | :--- | :--- |
| **pfSense Router / Firewall** | `192.168.10.1` | WAN routing, DHCP, VLAN firewall rules, Suricata 7 IDS, Telegraf metrics |
| **5-Port Managed Gigabit Switch** | `192.168.10.2` | 802.1Q VLAN trunking between pfSense, Docker host, APs, and isolated work port |
| **Docker Host (`docker-host`)** | `192.168.10.10` | Ubuntu LTS host running the Docker Compose core stack and Suricata forwarder |
| **3-Node Wi-Fi Mesh APs** | `192.168.10.21` – `192.168.10.23` | Primary AP wired to switch + two wireless-backhaul mesh nodes |

### Subnets & VLANs

- **Primary LAN (`192.168.10.0/24`)**: Trusted home servers, workstations, and smart-home devices. Gateway `192.168.10.1`, DNS `192.168.10.10` (Pi-hole).
- **Isolated Work VLAN — VLAN `20` (`WORK`, `192.168.20.0/24`)**:
  - Gateway: `192.168.20.1`
  - DHCP Pool: `192.168.20.100` – `192.168.20.200`
  - DNS: Public resolvers (`1.1.1.1`, `8.8.8.8`) directly, bypassing internal Pi-hole
  - Switch port 5 trunks VLAN 1 (untagged) and VLAN 20 (tagged) to pfSense; the dedicated work port is untagged PVID `20`.
  - Firewall rules block VLAN 20 from reaching `192.168.10.0/24` and pfSense `(self)` management interfaces while allowing internet egress.

## 2. Zero-Port-Forwarding Internal HTTPS (`*.home.example.com`)

No inbound WAN ports are opened on pfSense. Internal services are still accessed over valid Let's Encrypt HTTPS:

1. **Split-Horizon Wildcard DNS (Pi-hole)**:
   - Pi-hole sets `FTLCONF_misc_dnsmasq_lines: "address=/home.example.com/192.168.10.10"`.
   - Every `*.home.example.com` subdomain resolves internally to Caddy on `192.168.10.10` while keeping the root public domain intact externally.
2. **Wildcard TLS Termination (Caddy + Cloudflare DNS-01)**:
   - A custom multi-stage Caddy image ([`caddy/Dockerfile`](../caddy/Dockerfile)) bundles `github.com/caddy-dns/cloudflare`.
   - Caddy proves domain ownership via a scoped Cloudflare DNS-01 API token and serves valid wildcard certificates for `ha.home.example.com`, `grafana.home.example.com`, `pihole.home.example.com`, `influx.home.example.com`, `pfsense.home.example.com`, `portal.home.example.com`, and `activity.home.example.com`.
3. **Host-Networked Smart Home Containers**:
   - `homeassistant` and `matter-server` run with `network_mode: host` so mDNS/Matter discovery works directly on `192.168.10.0/24`.
   - Caddy proxies `ha.home.example.com` to `192.168.10.10:8123`, and Home Assistant trusts `127.0.0.1/32`, `192.168.10.10/32`, and the Docker bridge subnet (`172.18.0.0/16`).

## 3. Telemetry & Observability Pipeline

```text
pfSense (Telegraf) ─────────────────────────┐
pihole-stats (Pi-hole v6 API, 60s poll) ────┼──▶ InfluxDB 2.7 (buckets: pfsense, hass)
Home Assistant (state stream) ──────────────┘         │
                                                       ├──▶ Grafana (4 Flux dashboards)
                                                       └──▶ Homelab Portal (read-only HUD)
```

- **Grafana Dashboards**:
  - `pfSense`: System CPU/RAM/disk, gateway latency, interface throughput, packet filter stats
  - `Suricata IDS`: Alert volume, severity breakdown, top signatures and source/target IPs
  - `Pi-hole DNS`: Total/blocked queries, block percentage, active clients, top blocked domains
  - `Home Assistant`: Smart-home entity states and trends from the `hass` bucket

## 4. Container Hardening Baseline

Every service in [`docker-compose.yml`](../docker-compose.yml) and [`services/suricata-discord-forwarder/docker-compose.yml`](../services/suricata-discord-forwarder/docker-compose.yml) enforces:

- **Log Rotation**: `json-file` driver capped at `max-size: 10m`, `max-file: 3`
- **Memory Caps**: Explicit `mem_limit` bounds (`128m` to `1536m`) to prevent OOM cascades
- **Healthchecks**: HTTP, TCP socket, or process-level `healthcheck` probes
- **Least-Privilege Tokens**: Separate InfluxDB tokens for `pihole-stats` (write) and `homelab-portal` (read-only) rather than sharing the admin token
