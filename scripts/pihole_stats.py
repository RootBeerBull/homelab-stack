"""Copy Pi-hole v6 statistics into InfluxDB 2 once a minute."""
import json
import os
import time
import urllib.error
import urllib.parse
import urllib.request

PIHOLE = os.environ.get("PIHOLE_URL", "http://pihole")
PASSWORD = os.environ["PIHOLE_PASSWORD"]
INFLUX = os.environ.get("INFLUX_URL", "http://influxdb:8086")
TOKEN = os.environ["INFLUX_TOKEN"]
ORG = os.environ.get("INFLUX_ORG", "homelab")
BUCKET = os.environ.get("INFLUX_BUCKET", "pfsense")
INTERVAL = int(os.environ.get("INTERVAL", "60"))
sid = None


def call(url, data=None, headers=None):
    req = urllib.request.Request(url, data=data, headers=headers or {})
    with urllib.request.urlopen(req, timeout=10) as r:
        body = r.read()
    return json.loads(body) if body else {}


def login():
    global sid
    body = json.dumps({"password": PASSWORD}).encode()
    sid = call(f"{PIHOLE}/api/auth", body, {"Content-Type": "application/json"})["session"]["sid"]


def api(path):
    # Reuse one session; log in again only when it expires.
    if sid is None:
        login()
    try:
        return call(PIHOLE + path, headers={"X-FTL-SID": sid})
    except urllib.error.HTTPError as e:
        if e.code != 401:
            raise
        login()
        return call(PIHOLE + path, headers={"X-FTL-SID": sid})


def tag(value):
    return value.replace("\\", "\\\\").replace(",", "\\,").replace(" ", "\\ ").replace("=", "\\=")


def collect():
    s = api("/api/stats/summary")
    q = s["queries"]
    lines = [
        f"pihole total={int(q['total'])}i,blocked={int(q['blocked'])}i,"
        f"percent_blocked={float(q['percent_blocked'])},"
        f"clients={int(s['clients']['active'])}i,"
        f"blocklist={int(s['gravity']['domains_being_blocked'])}i"
    ]
    for d in api("/api/stats/top_domains?blocked=true&count=10")["domains"]:
        lines.append(f"pihole_blocked,domain={tag(d['domain'])} count={int(d['count'])}i")
    return "\n".join(lines)


def write(lines):
    query = urllib.parse.urlencode({"org": ORG, "bucket": BUCKET})
    call(f"{INFLUX}/api/v2/write?{query}", lines.encode(), {"Authorization": f"Token {TOKEN}"})


if __name__ == "__main__":
    while True:
        try:
            write(collect())
        except Exception as e:
            print(f"error: {e}", flush=True)
        time.sleep(INTERVAL)
