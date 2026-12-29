# Isolated Game Server Host (`game-host`)

Sanitized reference configuration for running a Dockerized **Valheim** dedicated server on an isolated **VLAN 30 (`GAMES`, `192.168.30.0/24`)** host, exposed to external friends exclusively over **Tailscale WireGuard Node Sharing** (`tag:game-host`) with zero inbound router port forwards.

## Architecture Highlights

- **Zero WAN Exposure**: No UDP `2456-2457` router port forwards. Friends stay on their own tailnets and receive a Node Share invite targeting only `tag:game-host`.
- **Default-Deny Tailscale Grants**: See [`tailscale-policy.example.hujson`](./tailscale-policy.example.hujson). `autogroup:shared` is restricted strictly to `udp:2456-2457` (no SSH, no subnet routes, no exit node, no catch-all `*` rule).
- **Direct UDP Transport**: Crossplay (`-crossplay`) is left off for direct peer-to-peer UDP over Tailscale and LAN.
- **Host Isolation**:
  - Dedicated managed switch port (untagged VLAN 30, PVID `30`).
  - pfSense blocks VLAN 30 from initiating connections to LAN (`192.168.10.0/24`), WORK (`192.168.20.0/24`), and pfSense `(self)`.
  - Default-deny `ufw` allows `22/tcp` and `2456:2457/udp` only from LAN and `tailscale0`, plus `41641/udp` for direct WireGuard NAT traversal.
  - Key-only SSH (`/etc/ssh/sshd_config.d/99-hardening.conf`).
- **Default Host DNS**: Leaves `systemd-resolved` untouched (no local Pi-hole loop complexity).

## Quick Start

1. Enroll the host into Tailscale with the game-host tag only (after saving [`tailscale-policy.example.hujson`](./tailscale-policy.example.hujson) in Tailscale Admin):

```bash
sudo tailscale up --advertise-tags=tag:game-host --accept-routes=false
```

2. Copy `.env.example` to `.env` (`chmod 600 .env`) and set a strong `VALHEIM_SERVER_PASS` (and optional `ADMINLIST_IDS`):

```bash
cp .env.example .env
chmod 600 .env
docker compose up -d
```

3. Connect:
   - **LAN client**: `192.168.30.10:2456`
   - **Shared Tailscale friends**: `game-host.tailnet-example.ts.net:2456` *(MagicDNS FQDN avoids IP collisions)*

## Read-Only Telemetry (`game-status`)

An optional zero-dependency Python stdlib HTTP daemon binds strictly to `192.168.30.10:8090` (UFW-restricted to the Docker host `192.168.10.10` only) so `homelab-portal` can pull:

- `GET /health` — liveness check
- `GET /status` — host CPU/RAM/disk/uptime + total active player count + game summaries
- `GET /games/valheim` — world name, version, active player character names, last session summary, and total recorded session count (no SteamIDs exposed)
- `GET /games/valheim/sessions?limit=50` — persistent SQLite play-session history (who played, start/end timestamps, duration, and per-player totals; unspawned connection attempts and death/respawn transitions are filtered out)

## Backups & Maintenance

- Valheim's container creates rolling 7-day zip backups in `./config/backups` and auto-updates only when `0` players are connected (`UPDATE_IF_IDLE: "true"`).
- Because VLAN 30 cannot initiate connections into the LAN, schedule an off-host **pull** (e.g., `scp`/`rsync` from a trusted LAN host) rather than pushing backups from `game-host`.
- During play, verify peers report `direct` (not `relay`) in `tailscale status` for lowest latency.
