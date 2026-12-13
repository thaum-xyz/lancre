#!/bin/bash
# Boot-partition files for `hmi` before first boot (docs/how-to/rebuild-hmi.md).
# Needs TS_AUTHKEY (one-off Tailscale key) in the environment. MQTT_PASSWORD is optional:
# set, LNXlink logs in to Mosquitto as MQTT_USER (default `panel`, the Home Assistant user); unset, no login.
# SSH keys for `pi`: every key the agent offers, else SSH_PUBKEY (default ~/.ssh/id_rsa.pub).
set -euo pipefail
B=${1:-/Volumes/bootfs}
D=$(cd "$(dirname "$0")" && pwd)
[ -f "$B/config.txt" ] || { echo "ABORT: $B/config.txt missing"; exit 1; }
: "${TS_AUTHKEY:?set TS_AUTHKEY}"
MQTT_PASSWORD=${MQTT_PASSWORD:-}; MQTT_USER=${MQTT_PASSWORD:+${MQTT_USER:-panel}}
case "$MQTT_PASSWORD" in *[\|\'\&\\]*) echo "ABORT: MQTT_PASSWORD has one of | ' & \\"; exit 1 ;; esac
KEYS=$(ssh-add -L 2>/dev/null | grep -E '^(ssh|ecdsa|sk)-' || cat "${SSH_PUBKEY:-$HOME/.ssh/id_rsa.pub}" 2>/dev/null || true)
[ -n "$KEYS" ] || { echo "ABORT: no SSH public key from the agent or SSH_PUBKEY"; exit 1; }
KEYS="$KEYS" awk '/@SSH_KEYS@/ { n = split(ENVIRON["KEYS"], k, "\n"); for (i = 1; i <= n; i++) print "      - " k[i]; next } { print }' "$D/user-data" > "$B/user-data"
cp "$D/network-config" "$B/network-config"
[ -s "$B/meta-data" ] || printf 'instance-id: hmi-%s\n' "$(date +%F)" > "$B/meta-data"
# First boot keeps the MQTT login in /etc/hmi-secrets.env and deletes this file.
printf "MQTT_USER='%s'\nMQTT_PASSWORD='%s'\nTS_AUTHKEY='%s'\n" "$MQTT_USER" "$MQTT_PASSWORD" "$TS_AUTHKEY" > "$B/hmi-secrets.env"
# Spotlight's folder on the card is unreadable; that must not abort the script.
{ dot_clean -m "$B"; find "$B" -name '._*' -delete; } 2>/dev/null || true
ls -l "$B/user-data" "$B/network-config" "$B/meta-data" "$B/hmi-secrets.env"
echo "MQTT: ${MQTT_USER:-no login}"; echo "SSH keys for pi:"; printf '%s\n' "$KEYS" | awk '{print "  " $1, substr($2, 1, 16) "…", $3}'
