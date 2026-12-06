#!/bin/sh
set -u

CONFIG=/config/sabnzbd.ini

misc() {
    awk -F ' = ' -v key="$1" '
        /^\[/ { misc = ($0 == "[misc]"); next }
        misc && $1 == key { sub(/^[^=]*= /, ""); gsub(/^"|"$/, ""); print; exit }
    ' "$CONFIG" 2>/dev/null
}

port=$(misc port)
case $port in ''|*[!0-9]*) port=8080 ;; esac

host=$(misc host)
case $host in
    ''|0.0.0.0|::|'[::]') host=localhost ;;
    \[*) ;;
    *:*) host="[$host]" ;;
esac

root=$(misc url_base | sed 's#^/*##; s#/*$##')
[ -z "$root" ] || root="/$root"

case $(misc enable_https) in
    1) schemes="https http" ;;
    *) schemes="http https" ;;
esac

for scheme in $schemes; do
    curl -fsSgk --max-time 2 "$scheme://$host:$port$root/api?mode=version&output=json" | grep -q '"version"' && exit 0
done
exit 1
