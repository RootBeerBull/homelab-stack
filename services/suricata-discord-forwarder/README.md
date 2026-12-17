# Suricata Discord Forwarder

A lightweight, zero-external-dependency Python 3 service that receives Suricata EVE JSON alerts over UDP syslog from pfSense, enriches them with local context and OSINT threat intelligence, deduplicates noisy bursts, and posts color-coded embeds to Discord.

## How It Works

1. **Syslog Listener (`UDP 5514`)**: Listens for remote syslog lines containing Suricata EVE JSON (`alert` / `drop` events) exported by pfSense (`local4.notice`).
2. **Severity & SID Filtering**: Drops alerts above `MAX_SEVERITY` (default `3`, matching High/Medium/Low) or matching comma-separated `IGNORE_SIDS`.
3. **Deduplication**: Suppresses repeated `(sid, source_ip, dest_ip, target_host)` alerts within `DEDUP_SECONDS` (default `300s`), attaching a suppressed-count summary when the window expires.
4. **Local & OSINT Enrichment**:
   - Queries **Pi-hole** (v6 API) and **Net Activity** (`http://activity:3090`) to attribute internal client devices and recent DNS lookups.
   - Runs zero-key OSINT lookups against **Spamhaus DROP / ASN-DROP**, **Shodan InternetDB**, **IP Geo/ASN**, and **RDAP** domain-age checks, plus optional **VirusTotal** and **AbuseIPDB** APIs (rate-limited and cached locally in SQLite at `/app/data/osint_cache.db`).
5. **Discord Delivery**: Formats severity-colored embeds (`HIGH` red, `MEDIUM` orange, `LOW` blue) with direct links to the pfSense Suricata Alerts page and Net Activity UI, optionally mentioning `DISCORD_MENTION`.

## Setup

1. Ensure the main stack (`homelab_default` network) is running.
2. Copy `.env.example` to `.env` and set `DISCORD_WEBHOOK_URL` (plus optional `DISCORD_MENTION`, `PIHOLE_PASSWORD`, and OSINT API keys).
3. Start the container:

```bash
docker compose up -d --build
```

4. Configure pfSense **System -> Advanced -> Networking / Syslog** (or Suricata EVE syslog output) to send EVE JSON logs to `192.168.10.10:5514` over UDP.
