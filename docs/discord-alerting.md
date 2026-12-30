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

To eliminate alert fatigue, operational checks are consolidated into **4 exception-only automations** backed by an append-only daily Markdown archive (`logs/YYYY-MM-DD.md`, mirrored to cloud storage for 90-day retention). Everything is logged on every run, while Discord only receives notifications via [`scripts/send-discord-alert.ps1`](../scripts/send-discord-alert.ps1) (with `-MessageFile`) when something needs attention:

| Cadence | Automation | Checks Included | Discord Trigger |
| :--- | :--- | :--- | :--- |
| Daily | Homelab Ops | Containers, RAM/disk, HTTPS/DNS, pfSense, 24h Suricata alerts & new SIDs, Pi-hole DNS anomalies, `*.home.example.com` TLS/WAN, backup freshness, new LAN MACs, image updates | Silent when OK; single combined alert on outages, anomalies, security events, or newly seen persistent items (deferred to weekly after initial alert) |
| Daily | Morning Briefing | Calendar, actionable unread email, weather hazards, homelab one-liner | Silent unless actionable (events, emails needing reply, weather hazard, or outage) |
| Daily | Evening Check | Unanswered emails, tomorrow's calendar, overnight weather hazards, critical smart-home check-ins, new LAN MACs | Silent unless actionable (emails, events, freeze/storm risk, critical device outage, or unknown MAC) |
| Weekly | Homelab & Security Audit | Full-stack pfSense & Docker audit, 7-day Suricata alerts & log hygiene, active persistent reminders, 7-day log roll-up | Active issues, security findings, persistent reminders, or prioritized weekly improvement suggestions |

Configurable thresholds and notify-once state (`alert-state.json`) suppress repetitive noise such as transient 1% WAN packet loss, already-reported reboot/image-update reminders, and expected passive IoT devices.

## 3. Webhook & Mention Secret Handling

Both the Python forwarder and [`scripts/send-discord-alert.ps1`](../scripts/send-discord-alert.ps1) resolve secrets outside git-tracked files:

- **Docker containers**: Read `DISCORD_WEBHOOK_URL` and `DISCORD_MENTION` from gitignored `.env`.
- **PowerShell script**: Checks `-WebhookUrl`, then `$env:DISCORD_WEBHOOK_URL`, then a gitignored `scripts/webhook.txt` (and `scripts/mention.txt` for `<@YOUR_DISCORD_USER_ID>`).
