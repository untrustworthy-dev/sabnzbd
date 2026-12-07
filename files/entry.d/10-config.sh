#!/bin/sh
set -eu

/opt/venv/bin/python - /config/sabnzbd.ini <<'PY'
import ipaddress
import os
import re
import socket
import sys

from configobj import ConfigObj

path = sys.argv[1]
env = os.environ.get


def resolve(host):
    try:
        return str(ipaddress.ip_address(host))
    except ValueError:
        if re.fullmatch(r"[0-9.]+", host):
            sys.exit(f"SABNZBD_IP '{host}' is not a valid IP")
    for family in (socket.AF_INET, socket.AF_INET6):
        try:
            return socket.getaddrinfo(host, None, family, socket.SOCK_STREAM)[0][4][0]
        except socket.gaierror:
            pass
    sys.exit(f"SABNZBD_IP '{host}' is not an IP and does not resolve")


web_host = resolve(env("SABNZBD_IP") or "0.0.0.0")
port = env("SABNZBD_PORT", "")
web_port = int(port) if re.fullmatch(r"[0-9]+", port) and 0 < int(port) <= 65535 else 8080
root = env("SABNZBD_WEBROOT", "").strip("/")
url_base = f"/{root}" if root else ""

print(f"Setting SABnzbd url_base to '{url_base}', host to {web_host}, port to {web_port}")

cfg = ConfigObj(path, encoding="utf-8", interpolation=False)
misc = cfg.setdefault("misc", {})
misc.setdefault("enable_https", "0")
misc.setdefault("download_dir", "/downloads/incomplete")
misc.setdefault("complete_dir", "/downloads/complete")
misc["host"] = web_host
misc["port"] = str(web_port)
misc["url_base"] = url_base
if (whitelist := env("SABNZBD_HOST_WHITELIST")) is not None:
    misc["host_whitelist"] = whitelist

if env("SABNZBD_TRUST_SUBNET", "").lower() in ("1", "true", "yes"):
    address = ipaddress.ip_address(web_host)
    if address.version == 4 and not address.is_unspecified:
        network = str(ipaddress.ip_network(f"{web_host}/24", strict=False))
        misc["xff_trusted_hosts"] = [network]
        print(f"Setting SABnzbd xff_trusted_hosts to {network}")
    else:
        print("SABNZBD_TRUST_SUBNET needs SABNZBD_IP to be a specific IPv4 address, not trusting any network", file=sys.stderr)

cfg.write()
PY
