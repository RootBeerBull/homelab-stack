# Discord Alerting & Scheduled Automation Flow

All real-time security alerts and scheduled homelab health digests are delivered to a private Discord channel via webhooks—never hardcoding webhook URLs or user IDs in committed files.

## 1. Real-Time Suricata Alert Flow (`UDP 5514`)

```text
pfSense Suricata (EVE JSON)
   │  UDP 5514
   ▼
suricata-discord-forwarder
   ├─ Filter: severity <= MAX_SEVERITY, skip IGNORE_SIDS
   ├─ Dedup:  5-minute window per (sid, src_ip, dst_ip, host)
   ├─ Enrich: Pi-hole DNS + Net Activity device context
   └─ Enrich: Spamhaus DROP, Shodan InternetDB, Geo/ASN, RDAP (+ optional VT/AbuseIPDB)
   │  HTTPS POST (DISCORD_WEBHOOK_URL)
   ▼
Discord Channel (severity-colored embed + direct portal/pfSense links)
```

- **Severity Colors**:
  - Severity `1` (`HIGH`): Red (`15158332`)
  - Severity `2` (`MEDIUM`): Orange (`15105570`)
  - Severity `3` (`LOW`): Blue (`3447003`)
- **Alert Fatigue Protection**: Repeated identical alerts within `DEDUP_SECONDS` (default `300`) are suppressed and summarized on the next notification.

## 2. Scheduled Operational Digests

Operational checks run on a schedule and call [`scripts/send-discord-alert.ps1`](../scripts/send-discord-alert.ps1) with `-MessageFile` (preventing shell-escaping issues on multi-line reports):

| Cadence | Check | Discord Trigger |
| :--- | :--- | :--- |
| Every 4h | Unknown Device Watch (new MACs vs baseline) | On unknown MAC detected |
| Daily | Homelab Health (containers, RAM/disk, HTTPS/DNS, pfSense) | On degraded health |
| Daily | Security Digest (24h Suricata forwarder alerts & new SIDs) | On alerts / new SIDs |
| Daily | DNS Anomaly (Pi-hole 8-day trend & per-device query spikes) | On anomalies |
| Daily | TLS & WAN Check (`*.home.example.com` cert expiry, ACME logs, WAN IP) | On expiry risk / WAN change |
| Daily | Backup Check (snapshot freshness & offsite sync health) | On stale/failed backup |
| Daily | Container Image Update Check (`docker buildx imagetools inspect`) | On new upstream digests |
| Weekly | Full Homelab Stack & Suricata Maintenance Audit | Always posts summary |

## 3. Webhook & Mention Secret Handling

Both the Python forwarder and [`scripts/send-discord-alert.ps1`](../scripts/send-discord-alert.ps1) resolve secrets outside git-tracked files:

- **Docker containers**: Read `DISCORD_WEBHOOK_URL` and `DISCORD_MENTION` from gitignored `.env`.
- **PowerShell script**: Checks `-WebhookUrl`, then `$env:DISCORD_WEBHOOK_URL`, then a gitignored `scripts/webhook.txt` (and `scripts/mention.txt` for `<@YOUR_DISCORD_USER_ID>`).
