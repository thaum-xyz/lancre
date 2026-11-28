# Swap `home` to HAOS

**Done 2026-11-28** by the maintainer on site, 09:43-10:41 CET ([record](https://github.com/thaum-xyz/lancre/issues/15)). Kept as the procedure; what the day changed is under [Corrections](#corrections-from-2026-11-28).
One page for swap day: the old SD card and USB stick come out of `home`, the [prepared card](rebuild-home.md) goes in, and the newest configuration is restored onto it. **H** = a household member at the Pi (physical steps only); **R** = remote, over Tailscale from a Mac with the `lancre` repo. Takes about 30 min; heating relays hold their state while nothing runs. Undo: [rollback](rollback.md).

## Before the day

| Item | Why |
|---|---|
| Card labelled "home HAOS 18.5 / Core 2025.9.4", built and checked on the spare | [build notes](../research/2026-11-18-haos-card-spare-pi.md) |
| Decide public access: without a Cloudflared app on the card, `zmc.krupa.net.pl` and `ssh-home.krupa.net.pl` stop at step 4 (they point at the old tunnel `home`); phones away from home lose Home Assistant until it is set up | open |
| Silence `scrapeConfig/lancre/node-exporter` and `/cloudflared` for `home` in ankhmorpork; they have no HAOS equivalent | they go down at step 4 |
| A labelled bag for the old SD card and USB stick | rollback kit |

## Steps

1. **R**: take a manual, unencrypted backup on the old system and copy it to the Mac (automatic backups are encrypted). Run from the `thaum-xyz` folder.

   ```sh
   { cat hass-zmc-token; echo; } | ssh pi@ssh-home.krupa.net.pl "docker exec -i homeassistant python3 -c 'import base64,sys;exec(base64.b64decode(sys.argv[1]))' $(base64 < lancre/hack/haos/backup-home.py | tr -d '\n') swap-$(date +%F)"
   ```

2. **R**: copy it to the Mac.

   ```sh
   ssh pi@ssh-home.krupa.net.pl 'sudo sh -c "cat /srv/homeassistant/config/backups/swap-$(date +%F)_*.tar"' > swap-$(date +%F).tar
   ```

3. **R**: shut the old system down.

   ```sh
   ssh pi@ssh-home.krupa.net.pl 'sudo shutdown -h now'
   ```

4. **H**: when the green LED has stopped blinking, unplug the network cable from `home`. Take out the SD card and the USB stick, put both in the bag.
5. **H**: insert the new card (label up, as the old one), leave the USB port empty, plug the network cable back in. The green LED blinks in a heartbeat within a minute.
6. **R**: the Tailscale node `home` is online within 5 min; the host shell answers.

   ```sh
   ssh -p 22222 root@home 'ha core info | grep ^version; ls /dev/i2c-1; ha apps logs eee51721_igor | tail -3'
   ```

7. **R**: upload the backup and restore Core only (about 1 min; Core version equal, nothing to download).

   ```sh
   ssh -p 22222 root@home 'cat > /mnt/data/supervisor/backup/swap.tar' < swap-YYYY-MM-DD.tar && ssh -p 22222 root@home 'ha backups reload && ha backups list'
   ```

8. **R**: restore it.

   ```sh
   ssh -p 22222 root@home 'ha backups restore <slug> --homeassistant'
   ```

9. **R**: repoint MQTT to the Mosquitto app, drop `server_host`, turn on the Core watchdog (the script is already on the card).

   ```sh
   ssh -p 22222 root@home 'sh /mnt/data/post-restore-fix.sh'
   ```

## Checks

| # | Check | Pass |
|---|---|---|
| 1 | igor log | `connected to broker`; no `remote I/O error` |
| 2 | Relays | `curl -s http://home:9101/metrics \| grep igor_relay_state_boolean` lists 8 relays; spare relay 2 on/off from HA answers |
| 3 | Heating | `climate.heating` heating ⇒ relays 5 and 1 follow within 3 min (`burner_follows_demand`) |
| 4 | igor not silent | `igor_mqtt_connected 1`; heartbeat automation runs every minute without errors |
| 5 | Recorder | Core log has no recorder errors; a `homeassistant` connection in `pg_stat_activity` on ankhmorpork `lancre/postgres` |
| 6 | Panel (**H**) | `hmi` shows the `dom` dashboard (reload the page if it shows a connection error) |
| 7 | ankhmorpork | `up{job=~"scrapeConfig/lancre/(igor\|homeassistant)"}` = 1 |
| 8 | Remote access | Tailscale `home` answers on 22, 22222, 8123; public access per the decision above |
| 9 | Failsafe with Core stopped | relays 1, 6, 7 off after the 2 min grace ([igor tests](https://github.com/thaum-xyz/lancre/issues/15)) |

Any of checks 1-5 failing and not fixable in 30 min: [rollback](rollback.md).

## After

Add the UNAS share `hasszmc` as backup location (Settings → System → Storage; NFS 192.168.40.10, export allows 192.168.20.4 only), update [network](../reference/network.md), drop the old scrape targets in ankhmorpork, keep the rollback kit until the soak ends.

## Cloudflare tunnel

The tunnel `home` moves with its credentials file; DNS records and Access policies at Cloudflare stay as they are. Start the app only after the old system is off: two connectors on one tunnel share the traffic.

1. Before shutting the old system down, copy the credentials file off it.

   ```sh
   ssh pi@ssh-home.krupa.net.pl 'sudo cat /root/.cloudflared/<tunnel-id>.json' > tunnel.json
   ```

2. After the swap, install the app without starting it.

   ```sh
   ssh -p 22222 root@home 'ha store add https://github.com/brenner-tobias/ha-addons && ha apps install 9074a9fa_cloudflared'
   ```

3. Put the credentials where the app looks for an existing tunnel.

   ```sh
   ssh -p 22222 root@home 'umask 077; cat > /mnt/data/supervisor/apps/data/9074a9fa_cloudflared/tunnel.json' < tunnel.json
   ```

4. Set the options from [the apps table](rebuild-home.md#apps) through the Supervisor API; `tunnel_name` must equal the tunnel's name or the app refuses to start.
5. Start the app, open the login URL from its log and authorise the zone (it needs its own `cert.pem`; about 1 min until it notices).

   ```sh
   ssh -p 22222 root@home 'ha apps start 9074a9fa_cloudflared && sleep 20 && ha apps logs 9074a9fa_cloudflared | grep -A1 "open the following URL"'
   ```

6. The log says `Existing Cloudflare Tunnel name matches config` and `already configured to route to your tunnel` for both hostnames; check `https://zmc.krupa.net.pl/` from a phone on LTE, then delete `tunnel.json` from the Mac.

## Corrections from 2026-11-28

| Sheet says | What happened |
|---|---|
| Leave the USB port empty | Only the old USB stick comes out; the inverter's RS485 adapter (`/dev/ttyUSB0`) stays in |
| Unplugging the network cable powers the Pi off | `home` has its own power supply; pull that too. Relays drop while it is off |
| Step 8 right after boot | Refused with `system is not running - startup`; wait until `ha info` shows `state: running` |
| **H** and **R** split | Done by one person on the house LAN; use `192.168.20.4` where the sheet says `home` |
| Add the UNAS share in Settings | Done through the Supervisor API (`POST /mounts`, NFS, usage `backup`), then both locations set in Home Assistant's backup settings |
| Check 9 | Five failsafe tests, all passed; see the record |
