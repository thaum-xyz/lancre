# Network

Hosts at lancre and what ankhmorpork reaches on them. Addresses and ports as seen on 2026-11-28, the day `home` moved to Home Assistant OS, and for `hmi` on 2026-11-29, the day it was rebuilt (sources: the hosts themselves and ankhmorpork `master`).

## Hosts

| Host | Hardware | Runs | LAN | Tailscale | Reached by |
|---|---|---|---|---|---|
| `home` | Pi 4, 4 GB, on the UniPi 1.1, own power supply | Home Assistant OS on a microSD: Core and the apps igor, Mosquitto, Terminal & SSH, Tailscale, Cloudflared, AirCast ([what is managed where](home-assistant.md)) | 192.168.20.4 (DHCP reservation) | 100.64.173.70, node `home` | host shell `ssh -p 22222 root@home`; SSH app `ssh root@home` or `ssh root@ssh-home.krupa.net.pl` |
| `hmi` | Pi 3B+ with PoE HAT and 7" touchscreen | Raspberry Pi OS Lite: Chromium in a cage kiosk showing the Panel dashboard, LNXlink (the device `hmi` in Home Assistant), node exporter ([rebuild](../how-to/rebuild-hmi.md)) | 192.168.20.3 (DHCP reservation for `b8:27:eb:a9:39:08`) | 100.111.14.26, node `hmi` | `ssh pi@hmi` over Tailscale or the house LAN |

Home Assistant is public at `https://zmc.krupa.net.pl/` through the Cloudflare tunnel `home`, run by the Cloudflared app since 2026-11-28 (the same tunnel the old host ran; `ssh-home.krupa.net.pl` goes to the SSH app); ankhmorpork's blackbox exporter probes it (`cluster="lancre"`).

## Ports scraped from ankhmorpork

Scrape jobs are `scrapeConfig/lancre/<name>`, defined in ankhmorpork [`k8s/apps/lancre/`](https://github.com/thaum-xyz/ankhmorpork/tree/master/k8s/apps/lancre); targets use the LAN addresses.

| Host:port | Job | Serves |
|---|---|---|
| `home:9101` | `igor` | igor `/metrics` ([metric list](../../igor/README.md#metrics)) |
| `home:8123` | `homeassistant` | Home Assistant `/api/prometheus`, bearer token from an ExternalSecret |
| `hmi:9100` | `node-exporter` | node exporter, with `hmi_panel_state` from the panel's page probe |
| `home:36500` | `cloudflared` | the Cloudflared app's metrics; the host port is enabled in the app's Network settings |

Mosquitto is the HAOS app (port 1883), with logins; Home Assistant and igor get theirs from the Supervisor, and LNXlink on `hmi` logs in as the Home Assistant user `panel` (the app accepts Home Assistant users).

## Off-site services

| Service | Address | Used by | How |
|---|---|---|---|
| Recorder database | `postgres-lb.lancre.ankhmorpork.thaum.xyz:5432`, database `homeassistant` | Home Assistant recorder, 30 days | CNPG cluster `postgres` in ankhmorpork namespace `lancre`; [how it was moved](../how-to/move-recorder-to-postgres.md) |
| Backup share | UNAS 192.168.40.10, NFS share `hasszmc`, directory `backups/` (export allows 192.168.20.4 only) | Home Assistant's automatic backup, daily | Supervisor mount `unas_hasszmc` (NFSv3); backups go to the card (3 kept) and the share (30 kept), encrypted, all apps included, no database |
| Health check | healthchecks.io | Home Assistant automation `healthchecks_ping`, every 15 min | outbound HTTPS from `home`; details in [Home Assistant](home-assistant.md#health-check) |
