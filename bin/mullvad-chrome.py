#!/usr/bin/env python3
"""mullvad-chrome — a separate Chrome instance routed through Mullvad; nothing else is.

Runs WireGuard in userspace (wireproxy) as a local SOCKS5 proxy and points a
dedicated Chrome profile at it. The system VPN and every other app stay untouched.
Quitting that Chrome stops the proxy.

    mullvad-chrome                 # random active relay in Germany
    mullvad-chrome -l se-sto       # country, city (se-sto) or relay hostname
    mullvad-chrome https://mullvad.net/en/check

First run registers one WireGuard device on the account in ~/.config/mullvad.key
(uses one of the account's 5 device slots); the key lives in ~/.local/state/mullvad-chrome.
"""

import argparse
import json
import random
import socket
import subprocess
import sys
import time
import urllib.request
from pathlib import Path

ACCOUNT_FILE = Path.home() / ".config/mullvad.key"
STATE = Path.home() / ".local/state/mullvad-chrome"
PORT = 25344
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
API = "https://api.mullvad.net"


def api(path, body=None, token=None):
    req = urllib.request.Request(API + path, data=json.dumps(body).encode() if body else None)
    req.add_header("Content-Type", "application/json")
    if token:
        req.add_header("Authorization", f"Bearer {token}")
    with urllib.request.urlopen(req, timeout=20) as r:
        return json.load(r)


def device():
    f = STATE / "device.json"
    if f.exists():
        return json.loads(f.read_text())
    priv = subprocess.run(["wg", "genkey"], capture_output=True, text=True, check=True).stdout.strip()
    pub = subprocess.run(["wg", "pubkey"], input=priv, capture_output=True, text=True, check=True).stdout.strip()
    token = api("/auth/v1/token", {"account_number": ACCOUNT_FILE.read_text().strip()})["access_token"]
    d = api("/accounts/v1/devices", {"pubkey": pub, "hijack_dns": False}, token)
    dev = {"name": d["name"], "private_key": priv, "ipv4": d["ipv4_address"], "ipv6": d["ipv6_address"]}
    STATE.mkdir(parents=True, exist_ok=True, mode=0o700)
    f.write_text(json.dumps(dev, indent=2))
    f.chmod(0o600)
    print(f"registered Mullvad device '{dev['name']}'", file=sys.stderr)
    return dev


def relay(loc):
    relays = api("/public/relays/wireguard/v2")["wireguard"]["relays"]
    hits = [r for r in relays if r["active"] and (r["hostname"] == loc or r["location"] == loc or r["location"].split("-")[0] == loc)]
    if not hits:
        sys.exit(f"mullvad-chrome: no active relay matches '{loc}'")
    return random.choice(hits)


def listening():
    with socket.socket() as s:
        return s.connect_ex(("127.0.0.1", PORT)) == 0


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("-l", "--location", default="de", help="country (de), city (de-fra) or relay hostname")
    p.add_argument("urls", nargs="*")
    a = p.parse_args()

    wp = None
    if not listening():
        dev, r = device(), relay(a.location)
        conf = STATE / "wireproxy.conf"
        conf.write_text(
            f"[Interface]\nPrivateKey = {dev['private_key']}\nAddress = {dev['ipv4']}, {dev['ipv6']}\nDNS = 10.64.0.1\n\n"
            f"[Peer]\nPublicKey = {r['public_key']}\nEndpoint = {r['ipv4_addr_in']}:51820\nAllowedIPs = 0.0.0.0/0, ::/0\n\n"
            f"[Socks5]\nBindAddress = 127.0.0.1:{PORT}\n"
        )
        conf.chmod(0o600)
        log = open(STATE / "wireproxy.log", "w")
        wp = subprocess.Popen(["wireproxy", "-c", str(conf)], stdout=log, stderr=log, start_new_session=True)
        for _ in range(50):
            if listening():
                break
            time.sleep(0.1)
        else:
            wp.kill()
            sys.exit(f"mullvad-chrome: wireproxy did not start, see {STATE / 'wireproxy.log'}")
        print(f"via {r['hostname']}", file=sys.stderr)

    chrome = [
        CHROME,
        f"--user-data-dir={STATE / 'chrome'}",
        f"--proxy-server=socks5://127.0.0.1:{PORT}",
        "--host-resolver-rules=MAP * ~NOTFOUND , EXCLUDE 127.0.0.1",
        "--force-webrtc-ip-handling-policy=disable_non_proxied_udp",
        "--no-first-run",
        "--no-default-browser-check",
        *a.urls,
    ]
    # Detached: Chrome runs, and when it quits the proxy we started goes with it.
    stop = f"; kill {wp.pid}" if wp else ""
    subprocess.Popen(["/bin/sh", "-c", f'"$@" >/dev/null 2>&1{stop}', "sh", *chrome], start_new_session=True)


if __name__ == "__main__":
    main()
