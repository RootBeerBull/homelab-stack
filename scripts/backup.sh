#!/usr/bin/env bash
# Snapshot backup of homelab data and configs into ./backups/<timestamp>
# Usage:  ./scripts/backup.sh   (run from repository root)
# Cron:   0 3 * * * /home/homelab/homelab/scripts/backup.sh >> /home/homelab/homelab/backup.log 2>&1
# Note:   Local snapshots are retained on-host; replicate ./backups offsite (e.g., encrypted rclone/restic) for disaster recovery.
set -euo pipefail
cd "$(dirname "$0")/.."

STAMP="$(date +%Y%m%d-%H%M%S)"
mkdir -p backups
chmod 700 backups
DEST="backups/${STAMP}"
mkdir -p "${DEST}"
chmod 700 "${DEST}"

INFLUX_STOPPED=0
cleanup() {
    if [ "${INFLUX_STOPPED}" -eq 1 ]; then
        echo "[!] Ensuring influxdb container is restarted..."
        docker compose start influxdb || true
    fi
}
trap cleanup EXIT

UID_GID="$(id -u):$(id -g)"

echo "[*] Backing up InfluxDB (stopping container for a consistent copy)..."
INFLUX_STOPPED=1
docker compose stop influxdb
docker run --rm -v "${PWD}:/src:ro" -v "${PWD}/${DEST}:/dest" python:3.13-alpine \
    sh -c "tar czf /dest/influxdb.tar.gz -C /src influxdb && chown -R ${UID_GID} /dest"
docker compose start influxdb
INFLUX_STOPPED=0

echo "[*] Backing up Pi-hole, Home Assistant, Matter, Grafana, Caddy, Portal, and Net Activity data..."
docker run --rm -v "${PWD}:/src:ro" -v "${PWD}/${DEST}:/dest" python:3.13-alpine \
    sh -c "tar czf /dest/pihole.tar.gz -C /src pihole && \
           tar czf /dest/homeassistant.tar.gz -C /src homeassistant && \
           tar czf /dest/matter-server.tar.gz -C /src matter-server && \
           tar czf /dest/grafana.tar.gz -C /src grafana && \
           tar czf /dest/caddy.tar.gz -C /src caddy && \
           tar czf /dest/portal-data.tar.gz -C /src portal/data && \
           tar czf /dest/activity-data.tar.gz -C /src activity/data && \
           chown -R ${UID_GID} /dest"

echo "[*] Copying docker-compose.yml, pihole_stats.py, and .env..."
cp docker-compose.yml "${DEST}/docker-compose.yml"
cp scripts/pihole_stats.py "${DEST}/pihole_stats.py"
cp .env "${DEST}/.env"
chmod 600 "${DEST}/.env"

echo "[*] Pruning to the 7 most recent backups..."
ls -1dt backups/*/ 2>/dev/null | tail -n +8 | xargs -r rm -rf

echo "[+] Backup complete: ${DEST}"
