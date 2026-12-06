#!/bin/sh
set -eu

/opt/venv/bin/python - /config/sabnzbd.ini <<'PY'
import os, sys
from configobj import ConfigObj

cfg = ConfigObj(sys.argv[1], encoding="utf-8", interpolation=False)
misc = cfg.setdefault("misc", {})

defaults = {
    "host": "0.0.0.0",
    "port": "8080",
    "url_base": os.environ.get("URL_BASE", "") + "/sabnzbd",
    "host_whitelist": os.environ.get("SABNZBD_HOST_WHITELIST", "localhost,sabnzbd"),
    "enable_https": "0",
    "download_dir": "/downloads/incomplete",
    "complete_dir": "/downloads/complete",
}

changed = False
for key, value in defaults.items():
    if key not in misc:
        misc[key] = value
        changed = True
if changed:
    cfg.write()
PY
