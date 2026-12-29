# pfSense & Suricata 7 IDS Integration

This guide documents how pfSense (`192.168.10.1`) feeds firewall telemetry, Suricata intrusion alerts, and Layer-7 flow metadata to the Docker host (`192.168.10.10`) without exposing raw configs or private network identifiers.

## 1. Suricata 7 Tuning on pfSense

Suricata runs on the LAN interface so alerts reflect post-NAT internal client IPs rather than only the WAN IP.

- **Enabled Rulesets**:
  - Emerging Threats Open (`ET Open`)
  - Feodo Tracker (C2 / botnet IP blocklist)
  - Abuse.ch SSL Blacklist (malicious TLS certificates & JA3 fingerprints)
- **Noise Reduction**:
  - Noisy protocol-anomaly rulesets (`*-events.rules` such as stream/http/app-layer parser events) are disabled so alerts remain actionable.
  - JA3 TLS fingerprinting is enabled for L7 visibility.
- **Alert Thresholding**:
  - The forwarder filters to `MAX_SEVERITY=3` (High, Medium, Low) and supports `IGNORE_SIDS` for known benign triggers.

## 2. Dual EVE JSON Syslog Streaming

pfSense forwards Suricata EVE JSON events over UDP remote syslog (`local4.notice`) to two specialized listeners on `192.168.10.10`:

| Destination | Protocol / Port | EVE Event Types | Purpose |
| :--- | :--- | :--- | :--- |
| `suricata-discord-forwarder` | `UDP 5514` | `alert`, `drop` | Deduplicated, OSINT-enriched real-time Discord embeds |
| `homelab-activity` | `UDP 5515` | `tls`, `http`, `quic`, `flow`, `dhcp` | Per-device L7 website/category timeline correlated with Pi-hole DNS |

### Why Dual Targets?

Separating security alerts (`5514`) from high-volume flow/SNI telemetry (`5515`) keeps the Discord alert pipeline fast and isolated with a tight `192m` memory cap, while Net Activity handles rolling SQLite aggregation and 30-day retention pruning independently.

## 3. VLAN 20 (`WORK`) & VLAN 30 (`GAMES`) Mutual Isolation Rules

In pfSense **Firewall -> Rules -> WORK**:

1. **Block** any source in `WORK net` (`192.168.20.0/24`) to `LAN net` (`192.168.10.0/24`).
2. **Block** any source in `WORK net` to `This Firewall` (pfSense management GUI/SSH/DNS).
3. **Block** any source in `WORK net` to `GAMES net` (`192.168.30.0/24`).
4. **Allow** `WORK net` to `*` (internet egress using public DNS `1.1.1.1` / `8.8.8.8`).

In pfSense **Firewall -> Rules -> GAMES**:

1. **Block** any source in `GAMES net` (`192.168.30.0/24`) to `LAN net` (`192.168.10.0/24`).
2. **Block** any source in `GAMES net` to `WORK net` (`192.168.20.0/24`).
3. **Block** any source in `GAMES net` to `This Firewall` (pfSense management GUI/SSH/DNS).
4. **Allow** `GAMES net` to `*` (internet egress for SteamCMD updates and Tailscale WireGuard using public DNS `1.1.1.1` / `8.8.8.8`).

Because primary LAN (`192.168.10.0/24`) retains outbound initiation into `GAMES net`, the Docker host can pull read-only telemetry (`TCP 8090`) and backups while the game host can never initiate connections back into the LAN.

## 4. Telegraf -> InfluxDB Metrics

pfSense's Telegraf package pushes host and firewall measurements into the InfluxDB `pfsense` bucket (`http://192.168.10.10:8086`):

- `cpu`, `mem`, `swap`, `disk`, `diskio`, `processes`, `system`
- `net` (WAN/LAN/VLAN interface counters)
- `pf` (packet filter states and drops)
- `suricata` (aggregate alert/drop counters)
