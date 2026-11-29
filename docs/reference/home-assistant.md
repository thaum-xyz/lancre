# Home Assistant on `home`

What runs in Home Assistant at lancre and where each part is configured. Read from the running system on 2026-11-28 (Core 2026.11.3 on Home Assistant OS). Versions are left out on purpose: Serwis › System › Aktualizacje lists them live. Hosts, addresses and scrape targets are in [network](network.md).

## Where things are managed

| Part | Managed by | Rule |
|---|---|---|
| Home Assistant OS, Supervisor, Core | Settings → System → Updates | someone at home for Core updates; a full backup first |
| Apps: igor, Mosquitto, Terminal & SSH, Tailscale, Cloudflared, AirCast | the app store (Settings → Apps) | igor comes from this repo, see [install igor](../how-to/install-igor-haos-app.md) |
| Custom cards and integrations | Core's built-in Marketplace | never copy files into `www/` or `custom_components/` by hand; a hand-copied card went 14 months without an update and broke on a frontend upgrade |
| YAML: thermostats, templates, `rest`, `rest_command` | `configuration.yaml`, `automations.yaml` | reload where the integration allows it; a new top-level section needs a restart |
| Login without a password on `hmi` | `homeassistant: auth_providers` in `configuration.yaml`: `trusted_networks` listed first, with 192.168.20.3, `allow_bypass_login` and `trusted_users` pinning it to the non-admin user `panel` | the panel's address must stay 192.168.20.3; listed second, a fresh browser on the panel gets the password form. Other addresses are only offered the password login |
| HTTP settings (trusted proxies) | Settings → System → Network; stored by Core | no `http:` block in YAML |
| Dashboards | storage mode, edited in the UI | text in Polish |

## From the Marketplace

| Repository | Kind | Used for |
|---|---|---|
| `nielsfaber/scheduler-component` | integration | the two heating schedules |
| `nielsfaber/scheduler-card` | card | editing schedules on Dom › Ogrzewanie |
| `wlcrs/huawei_solar` | integration | Huawei inverter over RS485 (`/dev/ttyUSB0`) |
| `PiotrMachowski/Home-Assistant-custom-components-GNE-PV-Monitoring` | integration | the ten micro-inverters, labelled "Afore" |

## Thermostats

Four `generic_thermostat` entities. Each re-sends its heater state every 3 minutes (`keep_alive`), which is what restores a relay after igor or the board restarts.

| Entity | Heater | Sensor | Presets (°C) | Start / stop |
|---|---|---|---|---|
| `climate.heating` | `input_boolean.room_heat_demand` | `sensor.temperature_inside` | comfort 20.2, home 19.5, eco 18, away 16 | default tolerances |
| `climate.water` | `switch.unipi_relay_1` | tank top probe | comfort 45, eco 43, away 35 | starts 5 below target, stops at target |
| `climate.sauna_ir` | `switch.unipi_relay_6` | sauna probe | target 50 | ±2 |
| `climate.sauna_fin` | `switch.unipi_relay_7` | sauna probe | target 80 | ±2 |

Hot water coasts about 5 °C past the point where heating stops (measured 2026-11-20 to 24: stops at 50 peaked at 54.6 to 55.4). Comfort is set to 45 so the tank peaks near 50.

The room thermostat cannot drive heat demand (relay 5) directly, because hot water needs it too. It sets `input_boolean.room_heat_demand`, and the automation `burner_follows_demand` keeps relay 5 equal to that demand OR relay 1.

## Automations

| Id | Does | On the heating path |
|---|---|---|
| `burner_follows_demand` | relay 5 = room demand OR hot-water valve; on change and every 3 min | yes |
| `1700344332331` | tries to switch heat demand off when Home Assistant shuts down | yes |
| `igor_heartbeat` | publishes `igor/ha/heartbeat` every minute; without it igor declares Home Assistant silent after 10 min | yes |
| `away_mode` | away switch: both schedules off and both thermostats to `away`; back on when switched off | yes |
| `hot_water_circulation` | hot-water draw on DI 5 → circulation pump 12 s, at most once per 60 min | no |
| `sauna_off_after_2h` | switches a sauna off after 2 h | no |
| `energy_dissipater_follows_export` | relay 8 follows PV export | no |
| `gne_pv_reload_when_silent` | reloads the micro-inverter integration when its data stops | no |
| `healthchecks_ping` | pings healthchecks.io every 15 min, only while relay 5 is available to Home Assistant | no |

Why each exists or was removed: [automation review of 2026-11-16](../research/2026-11-16-automation-review.md). The two schedules (`switch.schedule_447aa0` workdays, `switch.schedule_98066f` weekend) set presets by time; a manual change holds until the next slot.

## Health check

| Piece | Where |
|---|---|
| Ping URL | `healthchecks_ping_url` in `secrets.yaml` |
| Command | `rest_command.healthchecks_ping` |
| Schedule | automation `healthchecks_ping`, every 15 min; the check at healthchecks.io expects that period |
| Goes red when | Home Assistant is down, or igor's relays are unavailable to it for longer than the grace time |

## Dashboards

| Dashboard | Path | For |
|---|---|---|
| Dom | `/lovelace` (the built-in overview) | phones and desktops; the default for everyone |
| Panel | `/panel-hmi` | the wall panel `hmi`, 800x480, no scrolling; five tabs |
| Serwis | `/serwis-lancre` | admin only: UniPi terminals, automations, backups, updates |
| Dom (stary) | `/dom-stary` | the pre-2026-11-16 overview, hidden, admin only |

The Panel is laid out for exactly 800x480 (Chromium 156 on `hmi` since 2026-11-29, updated unattended). Check every tab on the panel after changing it or after a Core upgrade; the 2026.11 frontend's taller header clipped the thermostat card until the Dom tab was rearranged. ankhmorpork alerts (`HmiPanelDoesNotFit`) when the tab on screen needs scrolling.

## Wall panel

`hmi` is a device in Home Assistant, published over MQTT by LNXlink on the panel ([what runs there](../how-to/rebuild-hmi.md#what-ends-up-on-the-panel)).

| Entity | Kind | Does |
|---|---|---|
| Brightness | number, 0-100 | backlight level |
| Bash Screen | switch | backlight off / on |
| Bash Page | sensor | the page probe's last verdict: `ok`, `scrolls`, `disconnected`, `nopage`, `hung`, `nobrowser`, `stopped` |
| Bash Reload panel | button | restarts the browser |
| Systemd kiosk | switch | stops / starts the browser; the probe leaves a stopped browser alone |
| Bash Fan | select | PoE fan curve: `quiet` (off below 55 °C), `normal` (from 30 °C), `cool` (full speed by 55 °C) |
| Bash CPU temperature | sensor | °C; the CPU slows down at 60 °C |
| Restart, Shutdown | buttons | reboot or power off the Pi |

## Backups

Home Assistant's automatic backup runs daily, encrypted, with all apps and without the database (history is in Postgres). Copies go to the card (3 kept) and to the UNAS share (30 kept). ankhmorpork alerts when the last successful backup is stale.
