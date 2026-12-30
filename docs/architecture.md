# Architecture & Network Topology

This document describes the network layout, internal TLS reverse-proxy pattern, telemetry pipeline, and container hardening baseline used in this homelab.

> All IP subnets, VLAN IDs, hostnames, and domains below use sanitized example values (`192.168.10.0/24`, `192.168.20.0/24`, `192.168.30.0/24`, `*.home.example.com`).

![Homelab Architecture Overview](./images/architecture-overview.png)

## 1. Network Segmentation & Hardware Layout

| Component | Example IP | Role |
| :--- | :--- | :--- |
| **pfSense Router / Firewall** | `192.168.10.1` | WAN routing, DHCP, VLAN 20/30 firewall rules, Suricata 7 IDS, Telegraf metrics |
| **5-Port Managed Gigabit Switch** | `192.168.10.2` | 802.1Q VLAN trunking between pfSense, unmanaged LAN switch, workstation, work port, and VLAN 30 game host |
| **8-Port Unmanaged Gigabit Switch** | *(L2 only)* | Attached to managed switch Port 1 (VLAN 1 untagged) for Docker host, primary Wi-Fi AP, and spare LAN ports |
| **Docker Host (`docker-host`)** | `192.168.10.10` | Ubuntu LTS host running the Docker Compose core stack and Suricata forwarder |
| **Game Server Host (`game-host`)** | `192.168.30.10` | Dedicated Ubuntu LTS host on VLAN 30 running Dockerized game servers behind Tailscale Node Sharing |
| **3-Node Wi-Fi Mesh APs** | `192.168.10.21` – `192.168.10.23` | Primary AP wired to unmanaged switch + two wireless-backhaul mesh nodes |

### Subnets & VLANs

- **Primary LAN (`192.168.10.0/24`)**: Trusted home servers, workstations, and smart-home devices. Gateway `192.168.10.1`, DNS `192.168.10.10` (Pi-hole). Can initiate connections into VLAN 30 (`GAMES`) for SSH management, local play, and pull-only telemetry/backups.
- **Isolated Work VLAN — VLAN `20` (`WORK`, `192.168.20.0/24`)**:
  - Gateway: `192.168.20.1`
  - DHCP Pool: `192.168.20.100` – `192.168.20.200`
  - DNS: Public resolvers (`1.1.1.1`, `8.8.8.8`) directly, bypassing internal Pi-hole
  - Switch port 5 trunks VLAN 1 (untagged), VLAN 20 (tagged), and VLAN 30 (tagged) to pfSense; the dedicated work port is untagged PVID `20`.
  - Firewall rules block VLAN 20 from reaching `192.168.10.0/24`, `192.168.30.0/24`, and pfSense `(self)` management interfaces while allowing internet egress.
- **Isolated Game Server VLAN — VLAN `30` (`GAMES`, `192.168.30.0/24`)**:
  - Gateway: `192.168.30.1`
  - DHCP Pool: `192.168.30.100` – `192.168.30.200` (static lease `192.168.30.10` for `game-host`)
  - DNS: Public resolvers (`1.1.1.1`, `8.8.8.8`) directly, avoiding internal Pi-hole dependency
  - Dedicated managed switch port is untagged PVID `30` (removed from VLAN 1).
  - Firewall rules block VLAN 30 from reaching `192.168.10.0/24`, `192.168.20.0/24`, and pfSense `(self)` while allowing internet egress.

> **Hardware Note (Intel `e1000e` & IEEE 802.3az EEE):** Some unmanaged Gigabit switches advertise Energy-Efficient Ethernet (802.3az EEE), which can stall Linux hosts using the Intel `e1000e` driver while keeping link LEDs lit. Disabling EEE persistently via a `systemd` oneshot unit (`ethtool --set-eee <iface> eee off` `Before=network-online.target`) resolves the stall.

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
game-host (game-status API, TCP 8090 RO) ──────────────────▶ Homelab Portal (3rd node + Valheim players)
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

## 5. Game Server Host & Tailscale Node Sharing (`tag:game-host`)

External friends connect to dedicated game servers (e.g., Valheim on `UDP 2456-2457`) exclusively over **Tailscale WireGuard Node Sharing**—zero router port forwards are created:

- **Default-Deny `huJSON` Policy**: `tagOwners` assigns `tag:game-host` to `autogroup:admin`. Grants allow `autogroup:shared` strictly to `udp:2456-2457` (no SSH, no catch-all `*` rule, no subnet routes, no exit node). See [`services/game-host/tailscale-policy.example.hujson`](../services/game-host/tailscale-policy.example.hujson).
- **MagicDNS Addressing**: Shared players connect via `game-host.tailnet-example.ts.net:2456` to avoid IP collisions across separate tailnets; LAN clients connect directly to `192.168.30.10:2456`.
- **Host Hardening**: Default-deny `ufw` allows `22/tcp` and `2456-2457/udp` only from `192.168.10.0/24` and `tailscale0`, plus `41641/udp` for direct WireGuard NAT traversal; SSH is key-only.
- **Read-Only Telemetry Pull**: A minimal Python stdlib daemon (`game-status`) binds strictly to `192.168.30.10:8090` (UFW-restricted to `192.168.10.10` only) so `homelab-portal` can pull host metrics and live Valheim player names parsed from container logs without exposing management ports on `tailscale0`.
