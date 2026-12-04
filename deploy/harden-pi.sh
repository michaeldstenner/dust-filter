#!/bin/sh
# harden-pi.sh -- light, reversible hardening for the dust-filter Pi
# (a Raspberry Pi Zero W, Raspbian 10, systemd 241). Run FROM ANOTHER
# MACHINE; it applies everything over ssh. Idempotent: safe to re-run.
#
#   deploy/harden-pi.sh [user@host]
#   deploy/harden-pi.sh [user@host] --undo
#
# The target comes from the argument, else PI_HOST in the local deploy
# config (not in git): $DF2000_DEPLOY_CONF, default
# ~/.config/dust-filter/deploy.conf. Template:
# deploy/deploy.conf.example.
#
# Why (2026-11-28): df2000's sampling slowed from about 06:25 and its log
# stopped at 06:35 (last state MEDIUM), until a power cycle at 13:40. The
# OS outlived it: the Pi renewed its DHCP lease at 08:55, and later
# stopped answering. The fan was heard running; the relays were not
# observed in the gap. Cause unknown: the journal was RAM-only. So:
#   1. Wi-Fi power-save OFF, persistently: the classic cause of a Pi
#      Zero W dropping off the network. A systemd unit runs
#      `iwconfig wlan0 power off` at boot.
#   2. Hardware watchdog: systemd pets /dev/watchdog (BCM2835, 15 s max),
#      so a full hang should reboot the Pi. It does NOT cover df2000
#      alone stalling, so it may not have caught 2026-11-28. The reboot
#      and the relays' state across it are untested.
#   3. Persistent journal, capped at 50 MB (SD-card wear), so a next
#      wedge leaves evidence: `journalctl -b -1`.
# All three are NEW files (systemd drop-ins and one unit). No existing
# config file is edited, so --undo is: remove them, reload.
# Docs: docs/hardening.md.
set -eu
CONF=${DF2000_DEPLOY_CONF:-$HOME/.config/dust-filter/deploy.conf}
PI_HOST=
# shellcheck disable=SC1090
[ -r "$CONF" ] && . "$CONF"
HOST=$PI_HOST
MODE=apply
for a in "$@"; do
  case "$a" in --undo) MODE=undo ;; *) HOST=$a ;; esac
done
if [ -z "$HOST" ]; then
  echo "harden-pi.sh: no host: pass user@host or set PI_HOST in $CONF" >&2
  exit 2
fi

if [ "$MODE" = undo ]; then
  ssh -o BatchMode=yes -o ConnectTimeout=8 "$HOST" 'set -e
    sudo systemctl disable --now wifi-powersave-off.service 2>/dev/null || true
    sudo rm -f /etc/systemd/system/wifi-powersave-off.service \
      /etc/systemd/system.conf.d/10-watchdog.conf \
      /etc/systemd/journald.conf.d/10-persistent.conf
    sudo systemctl daemon-reexec
    sudo systemctl restart systemd-journald
    echo "undone (logs already in /var/log/journal are kept; remove by hand if wanted)"'
  exit 0
fi

ssh -o BatchMode=yes -o ConnectTimeout=8 "$HOST" 'set -e
say() { printf "== %s\n" "$*"; }

say "1/3 Wi-Fi power-save off (persistent)"
sudo tee /etc/systemd/system/wifi-powersave-off.service >/dev/null <<UNIT
# dust-filter: keep the Pi Zero W on the network (deploy/harden-pi.sh)
[Unit]
Description=Turn off Wi-Fi power saving on wlan0
After=sys-subsystem-net-devices-wlan0.device
Wants=sys-subsystem-net-devices-wlan0.device

[Service]
Type=oneshot
ExecStart=/sbin/iwconfig wlan0 power off
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
UNIT
sudo systemctl daemon-reload
sudo systemctl enable --now wifi-powersave-off.service >/dev/null 2>&1
/sbin/iwconfig wlan0 | grep -o "Power Management:[a-z]*"

say "2/3 hardware watchdog (systemd RuntimeWatchdogSec=15)"
sudo install -d -m 755 /etc/systemd/system.conf.d
printf "%s\n" "# dust-filter: reboot a wedged Pi (deploy/harden-pi.sh)" "[Manager]" \
  "RuntimeWatchdogSec=15" | sudo tee /etc/systemd/system.conf.d/10-watchdog.conf >/dev/null
sudo systemctl daemon-reexec
systemctl show -p RuntimeWatchdogUSec

say "3/3 persistent journal (capped at 50M)"
sudo install -d -m 755 /etc/systemd/journald.conf.d
printf "%s\n" "# dust-filter: keep logs across reboots (deploy/harden-pi.sh)" "[Journal]" \
  "Storage=persistent" "SystemMaxUse=50M" \
  | sudo tee /etc/systemd/journald.conf.d/10-persistent.conf >/dev/null
sudo install -d -m 2755 -g systemd-journal /var/log/journal
sudo systemd-tmpfiles --create --prefix /var/log/journal 2>/dev/null || true
sudo systemctl restart systemd-journald
sudo journalctl --flush
ls -ld /var/log/journal/*/ | head -1
say "done"'
