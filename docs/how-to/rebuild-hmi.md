# Rebuild `hmi`

**First done 2026-11-29** on site ([#38](https://github.com/thaum-xyz/lancre/issues/38)). `hack/hmi/` carries every fix from that day, but neither `user-data` nor `hmi-apply` has run on the panel or booted from a clean card; what went wrong is under [Corrections](#corrections-from-2026-11-29).
Builds a microSD card for the wall panel `hmi` (Pi 3B+, PoE HAT, 7" touchscreen) and swaps it in: Raspberry Pi OS Lite, Chromium in a cage kiosk, and LNXlink, which makes the panel a device in Home Assistant. **H** = someone at the panel; **R** = remote from a Mac with the `lancre` repo. About 20 min of first boot. Undo: put the old card back; nothing outside `hmi` depends on the new one.

| Needs | Value |
|---|---|
| Card | 16 GB or larger A1 microSD; the old card stays untouched as the rollback |
| Image | Raspberry Pi OS Lite (64-bit), Trixie, from [raspberrypi.com](https://www.raspberrypi.com/software/operating-systems/); it must be a cloud-init image (2025-11-24 or later) |
| Address | the router reserves 192.168.20.3 for `b8:27:eb:a9:39:08`; the login below depends on it |
| Panel user | Home Assistant user `panel`, not an administrator, local network only. It is also the MQTT login: the Mosquitto app accepts Home Assistant users (tested 2026-11-29). `trusted_users` pins 192.168.20.3 to its ID ([where](../reference/home-assistant.md#where-things-are-managed)); needs a Core restart. `trusted_networks` must be the first entry in `auth_providers`, or a fresh browser gets the password form |
| SSH keys | loaded in your agent (`ssh-add -L`); `prepare-card.sh` puts them on the card for user `pi` |
| Tailscale | a one-off auth key from the admin console |
| Files | [hack/hmi/](../../hack/hmi/): `user-data` (first boot: users, secrets, Tailscale, clone of this repo), `hmi-apply` with `rootfs/`, `config.txt` and `lnxlink.yaml.tpl` (everything else, [kept current](#change-the-panel)), `network-config` (wired DHCP, required at first boot), `prepare-card.sh` |

## What ends up on the panel

| Part | Runs as | May do | Config |
|---|---|---|---|
| `kiosk.service`: cage + Chromium | `kiosk` | show the page; Home Assistant trusts 192.168.20.3 | `/etc/default/kiosk` (URL, flags, invisible cursor theme) |
| `lnxlink.service` | `lnxlink` | MQTT login `panel`; write the backlight; start/stop `kiosk.service`; reboot, power off; run `hmi-fan` as root (its only sudo rule) | `/var/lib/lnxlink/lnxlink.yaml`, `/etc/polkit-1/rules.d/50-hmi-lnxlink.rules` |
| `hmi-probe.timer`, every minute | root | ask the page over Chromium's DevTools port (localhost:9222) whether it answers; restart `kiosk.service` after 3 bad probes; reboot when 3 restarts in 30 min did not help, at most once an hour | `/usr/local/bin/hmi-probe`; state in `/run/hmi-probe/state` |
| `hmi-fan` | root, through LNXlink | set the PoE fan curve: `quiet`, `normal`, `cool`; the choice survives reboots | `/usr/local/bin/hmi-fan`, `/var/lib/hmi-fan/mode` |
| earlyoom | package default | kill the largest process before the Pi runs out of memory | none |
| node exporter | package default | serve :9100, with `hmi_panel_state` from the probe | none |
| Tailscale | root | SSH path for `pi` | none |
| `hmi-apply.timer`, every 15 min | root | fetch `master` of this repo into `/opt/lancre` and run `hack/hmi/hmi-apply`: packages, files from `rootfs/`, LNXlink version and config, `config.txt` | `/etc/hmi-secrets.env` (MQTT login, root only) |
| unattended-upgrades | root | Debian and Raspberry Pi updates, reboot at 02:00 when needed | `/etc/apt/apt.conf.d/52unattended-upgrades-hmi` |

The dashboard needs only `kiosk.service` and `home:8123`; with LNXlink, Mosquitto or Tailscale down it keeps showing.

`hmi-apply` also edits `config.txt`: the PoE fan is driven by Linux (`dtoverlay=rpi-poe,i2c`) and the display overlay is loaded explicitly (`dtoverlay=vc4-kms-dsi-7inch`, `display_auto_detect=0`). With the stock settings the firmware drives the fan over the I2C bus the display uses, and the display came up without backlight and touch, or not at all.

## Change the panel

A merge to `master` under `hack/hmi/` reaches the panel within 15 min; whoever can merge is root on it. `hmi-apply` restarts only the units whose files changed, and a kiosk someone switched off stays off. The users in `user-data` are not covered: change those by hand, or rebuild.

| Change | Takes effect |
|---|---|
| `hmi-probe`, `hmi-fan`, `hmi-screen`, polkit, sudoers, apt | next run, nothing restarts |
| `kiosk.service`, `/etc/default/kiosk` | next run; the page reloads |
| `lnxlink.service`, `lnxlink.yaml.tpl`, `LNXLINK` version | next run; LNXlink restarts |
| `config.txt` | the 02:00 reboot of unattended-upgrades, or `sudo reboot` |
| a new unit | add it to the `systemctl enable` line in `hmi-apply` |

1. Apply now, and read what it did.

   ```sh
   ssh pi@hmi 'sudo systemctl start hmi-apply; journalctl -u hmi-apply -n 20 --no-pager'
   ```

2. Try a branch before merging; the timer would put `master` back.

   ```sh
   ssh pi@hmi 'sudo systemctl stop hmi-apply.timer && sudo git -C /opt/lancre fetch --depth 1 origin BRANCH && sudo git -C /opt/lancre checkout -f --detach FETCH_HEAD && sudo /opt/lancre/hack/hmi/hmi-apply'
   ```

3. Back to `master`.

   ```sh
   ssh pi@hmi 'sudo systemctl start hmi-apply.timer hmi-apply'
   ```

### Move a panel built before `hmi-apply`

1. Put the MQTT login back; first boot deleted it. Run on the panel, with the password from `panel.json`.

   ```sh
   sudo install -m 0600 /dev/stdin /etc/hmi-secrets.env <<< "MQTT_USER='panel'
   MQTT_PASSWORD='…'"
   ```

2. Clone and apply. LNXlink restarts once; the page does not reload unless `kiosk.service` or `/etc/default/kiosk` differ.

   ```sh
   sudo apt-get install -y git rsync && sudo git clone --depth 1 https://github.com/thaum-xyz/lancre /opt/lancre && sudo /opt/lancre/hack/hmi/hmi-apply
   ```

## Card

1. Flash the image with Raspberry Pi Imager 2.x, no customisation (or `xz -dc … | sudo dd`, as for [`home`](rebuild-home.md#card)).
2. With the boot partition mounted, copy the cloud-init files and the two secrets (`panel.json` holds the `panel` user's login, outside the repo).

   ```sh
   MQTT_PASSWORD="$(jq -r .password ../panel.json)" TS_AUTHKEY='tskey-auth-…' hack/hmi/prepare-card.sh /Volumes/bootfs && diskutil eject /Volumes/bootfs
   ```

## Swap

1. **R**: shut the old system down.

   ```sh
   ssh pi@ssh-hmi.krupa.net.pl 'sudo shutdown -h now'
   ```

2. **R**: remove the old node `hmi` in the Tailscale admin console, so the new one takes the name.
3. **H**: unplug the network cable (PoE: it is the power), swap the cards, old card into a labelled bag, plug the cable back in.
4. **R**: in the Tailscale admin console, disable key expiry for the new node `hmi` once it appears.
5. **R**: first boot waits for the clock, clones this repo, runs `hmi-apply` (packages and everything in `rootfs/`) and reboots once; the panel shows the dashboard about 20 min later. The screen stays dark until that reboot: the display settings only apply from the second boot. Until Tailscale is up, SSH from the house LAN.

   ```sh
   ssh pi@hmi 'cloud-init status --long; systemctl is-active kiosk lnxlink prometheus-node-exporter hmi-apply.timer'
   ```

## Checks

| # | Check | Pass |
|---|---|---|
| 1 | Cold boot, hands off (**H** looks) | Panel › Dom shown, no login prompt |
| 2 | All five tabs on the screen (**H**) | no scrolling, touch works |
| 3 | `free -m` after 10 min of tab switching; `journalctl -k \| grep -i oom` | more than 150 MB available; no OOM kill |
| 4 | Home Assistant → Settings → Devices → `hmi` | Brightness dims the screen; Screen off/on; Reload panel reloads the page; Systemd kiosk off/on; Fan changes the curve; CPU temperature reads; Restart comes back to check 1 |
| 5 | `sudo systemctl stop lnxlink` for a minute | dashboard keeps working |
| 6 | `curl -s hmi:9100/metrics \| head -1`; ankhmorpork `up{job="scrapeConfig/lancre/node-exporter",node="hmi"}` | answers; 1 |
| 7 | `ls /sys/class/backlight/ /dev/input/by-path/` after three cold boots | backlight and touchscreen present every time (Raspbian needed a reboot cron for a missing touchscreen) |
| 8 | `apt-cache policy chromium \| grep -A1 '\*\*\*'`; `sudo unattended-upgrade --dry-run -d 2>&1 \| grep -i 'allowed origins'` | Chromium's origin is in the allowed list |
| 9 | `cat /run/hmi-probe/state` on each tab; then hang the page: `sudo pkill -STOP -f -- '[-]-type=renderer'` (the brackets keep it from stopping your own shell) | `ok` on every tab (`scrolls` = the tab does not fit); after the hang, Bash Page in Home Assistant shows `hung` and the dashboard is back within 4 min, with no dialog on screen |

Probe states: `ok`, `scrolls`, `disconnected` (frontend lost Home Assistant), `nopage`, `hung`, `nobrowser`, `stopped` (kiosk switched off). `disconnected`, `nopage`, `hung` and `nobrowser` count as bad and lead to a restart; `stopped` is left alone and alerts after an hour.

Checks 1-3 failing and not fixable in 30 min: old card back in. Things to try first, in this order, in `/etc/default/kiosk`: add `--disable-gpu-rasterization`; add `--renderer-process-limit=1`; replace cage with labwc.

## After

| Where | Change |
|---|---|
| [Network](../reference/network.md) | `hmi` row: the new Tailscale address |
| ankhmorpork `k8s/apps/lancre/` | remove target `192.168.20.3:8099` from `scrapeconfig-cloudflared.yaml`; add `prometheusrule-hmi.yaml` with alerts on `hmi_panel_state` |
| Cloudflare Zero Trust | delete the tunnel behind `ssh-hmi.krupa.net.pl`, its DNS record and Access application |
| Old card | keep for a week, then wipe; it holds the tunnel credentials and an old restic key |

## Corrections from 2026-11-29

| Sheet said | What happened |
|---|---|
| cloud-init installs the packages | It ran with the image's build date as the clock; apt rejected the repositories' signatures and installed nothing. Installed by hand over SSH; `user-data` now waits for time sync and runs apt itself |
| Display works out of the box | Boot 1: display found, `failed to enable backlight: -5`, touchscreen probe failed. Boot 2: no display at all. Fixed with the two overlays above; clean on four boots since |
| Fan curve as one `dtparam` line | `config.txt` lines are cut at 98 characters; the curve was half applied and the fan ran at full speed. One line per step |
| The panel logs in by itself | It stopped at the password form until `trusted_networks` was moved first in `auth_providers` |
| Mosquitto login `hmi` | Not needed: the Mosquitto app accepts Home Assistant users, so LNXlink logs in as `panel` |
| No cursor without a mouse | cage draws one anyway and has no option for it; a transparent cursor theme hides it |
| Check 7, three cold boots | Three warm reboots; a cold boot from pulled power is untested |
| Check 3 after 10 min of tab switching, check 5 | Not run. Idle after 3 h 25 min: 471 MB available, no OOM kill |
