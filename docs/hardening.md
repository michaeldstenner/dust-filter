# Pi hardening (dust-filter controller)

The controller is a Raspberry Pi Zero W (Raspbian 10, systemd 241)
with a static DHCP lease on the home router, keyed on its MAC.

Site details (the ssh target, and as comments the address, MAC, router
and Wi-Fi network) live outside the repo, in
`~/.config/dust-filter/deploy.conf` on the machine you deploy from.
Copy `deploy/deploy.conf.example` there and fill it in. Example target:
`pi@192.0.2.10`.

## Why

On 2026-11-28 df2000's sampling slowed from about 06:25 and its log
stopped at 06:35 (last state MEDIUM), until a power cycle at 13:40. The
OS outlived it: the Pi renewed its DHCP lease at 08:55, then at some
point stopped answering on the network. The fan was heard running all
day; that a relay stayed latched is inferred, not observed. The cause is
unknown because the journal lived in RAM. (An earlier draft said "wedged
at 06:35"; this replaces it.)

## What `deploy/harden-pi.sh` sets (run it from another machine)

| Change | File on the Pi | Effect |
|---|---|---|
| Wi-Fi power-save off | `/etc/systemd/system/wifi-powersave-off.service` | removes one common cause of dropping off the network |
| Hardware watchdog | `/etc/systemd/system.conf.d/10-watchdog.conf` (`RuntimeWatchdogSec=15`) | a full hang should reboot the Pi (untested); does NOT cover df2000 alone stalling |
| Persistent journal | `/etc/systemd/journald.conf.d/10-persistent.conf` (50 MB cap) | `journalctl -b -1` after a wedge |

All new files; nothing existing is edited. Undo:
`deploy/harden-pi.sh --undo`.

## Monitoring

A healthcheck on another machine on the LAN fetches the web UI
(`http://<pi-address>:5000/`) every 10 minutes and sends a push
notification if it stops answering.

## Rebuilding the Pi (what a fresh SD card needs)

1. Raspbian 10 (or later), your login user, ssh, Wi-Fi to the home
   network (2.4 GHz; the Zero W has no 5 GHz). The static lease keys
   on the MAC, so it gets the same address again.
2. pigpiod, then the df2000 package (README: install section) and
   `/etc/df2000.yaml`.
3. Restore `/var/lib/df2000/runtime-settings.yaml` if kept (mode and
   thresholds), or set them in the web UI.
4. Run `deploy/harden-pi.sh`.
5. On the machine you deploy from, refresh the Pi's ssh host key (it
   changes with every re-image).
