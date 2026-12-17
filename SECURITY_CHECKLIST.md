# Sanitization & Pre-Publish Security Checklist

Use this checklist before your initial push—and before every future commit—to ensure no real secrets, private topology details, or personal device identifiers ever reach a public GitHub repository.

## 1. Automated Pre-Commit & Manual Scan

1. Install the repository's git hook once after cloning/initializing:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\install-hooks.ps1
```

2. Run a full working-tree scan manually at any time:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\secret-scan.ps1
```

3. **Add Private Guard Patterns Locally (Recommended)**:
   Create a gitignored `.secret-scan.local.txt` file in the repo root (one literal or regex per line, `#` for comments) containing your real private domain, real LAN subnet prefix, hostnames, SSID, and usernames. `secret-scan.ps1` automatically loads it during every pre-commit and manual scan without committing those patterns publicly.

## 2. Manual Scrubbing Checklist

### A. Discord & Notification Endpoints
- [ ] No live Discord webhook URLs (`https://discord.com/api/webhooks/<numeric_id>/<token>`)
- [ ] No Discord bot tokens or numeric user/channel/role snowflake IDs (`<@123456...>`)
- [ ] `webhook.txt` and `mention.txt` are gitignored and absent from git history

### B. Networking & Firewall Details
- [ ] Real LAN/VLAN subnets replaced with example ranges (`192.168.10.0/24`, `192.168.20.0/24`)
- [ ] Real personal domains / DDNS hostnames replaced with `home.example.com`
- [ ] No pfSense `config.xml` backups, DHCP static leases, MAC address tables, or Wi-Fi SSIDs/serials
- [ ] No public WAN IPs, VPN private keys, or custom private Suricata rules

### C. Service Secrets & Tokens
- [ ] `.env` and `secrets.yaml` are gitignored; only `.env.example` and `*.example` templates exist
- [ ] `docker-compose.yml` interpolates `${...}` variables—zero inline passwords or InfluxDB/Grafana tokens
- [ ] No VirusTotal, AbuseIPDB, Cloudflare DNS, or Home Assistant long-lived access tokens

### D. Host & Volume Paths
- [ ] No personal Windows/Linux usernames in script comments or paths (`C:\Users\<real>`, `/home/<real>`)
- [ ] Database and state volumes excluded (`influxdb/`, `pihole/`, `grafana/`, `homeassistant/config/`, `*.db`, `*.sqlite*`, `backups/`, `known-devices.json`)

## 3. Manual Search Patterns (Quick Verification)

Run these generic checks in PowerShell from the repository root before pushing:

```powershell
# 1. Live Discord webhooks or numeric user mentions
git grep -nE "discord(app)?\.com/api/webhooks/[0-9]+/|<@(!|&)?[0-9]{15,}>"

# 2. Private keys or common API token prefixes
git grep -nE "PRIVATE KEY|ghp_|github_pat_|AIza|xoxb-|sk-[A-Za-z0-9]{20,}"

# 3. Non-example private IPs (adjust exclusions if you choose different doc subnets)
git grep -nE "\b(10\.[0-9]{1,3}|172\.(1[6-9]|2[0-9]|3[01])|192\.168)\.[0-9]{1,3}\.[0-9]{1,3}\b" | Select-String -NotMatch "192\.168\.(10|20)\.|172\.18\.0\."
```

## 4. Recommended Two-Repo Workflow

Keep **two separate locations**:
1. **Private Live Environment** (on your Docker host / private backup): holds real `.env`, `Caddyfile`, `homeassistant/config/`, `known-devices.json`, `backup.log`, and snapshots.
2. **Public Documentation Repo** (`homelab-public`): holds only sanitized compose templates, `.example` configs, documentation, and generic helper scripts guarded by `.githooks/pre-commit` + `scripts/secret-scan.ps1`.
