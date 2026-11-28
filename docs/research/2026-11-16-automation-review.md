# Home Assistant automation review, 2026-11-16

One pass over every automation on `home` (HA Container 2025.9.4) after the Evok retirement and the heating presets. Decisions are the user's; the record is dated because the config keeps moving.

Sources, read 2026-11-16 ~16:20 UTC: `/srv/homeassistant/config` (`automations.yaml`, `configuration.yaml`, `.storage/scheduler.storage`, `.storage/core.config_entries`), HA REST API states, recorder event counts. "Runs" = `automation_triggered` events, old SQLite 2026-11-08 03:15 → 11-16 08:23 UTC plus Postgres since.

## Decisions

| # | Automation (id) | Trigger → action | Heating path | Last run / runs | Decision | Status |
|---|---|---|---|---|---|---|
| A1-A3 | `[theme]` night, day, startup (`0a1c…`, `3e60…`, `6574…`) | sun / HA start → `frontend.set_theme` | no | 2023 / 0 | delete | done 2026-11-16 |
| A4-A5 | Set heating mode to holiday / workday (`802e…`, `f451…`) | 02:00 by workday → `switch.holiday` (:7009) | no | 2022 / 0 | delete, with `switch.holiday` | done 2026-11-16 |
| A6 | Override expected temperature (`1597784570594`) | `climate.heating` target → `rest_command.thermostat_expected` (:7009) | no | 2022 / 0 | delete, with the `rest_command` | done 2026-11-16 |
| A7 | Get expected temperature (`1597825481298`) | `sensor.thermostat_expected` (:7009) → heating target | no | 2022 / 0 | delete, with the sensor | done 2026-11-16 |
| A8 | `automation.heater_new_flame_on/off` | registry orphans of the old Flame ON/OFF pair | no | 11-16 / 29 each | remove from registry | done 2026-11-16 |
| B1 | Burner follows demand (`burner_follows_demand`) | demand change + every 3 min → relay 5 = rooms OR relay 1 | yes | live | keep | decided 2026-11-16 |
| B2 | igor heartbeat (`igor_heartbeat`) | every minute → MQTT heartbeat | yes | live | keep | decided 2026-11-16 |
| B3 | Flame off hourly (`1700333006089`) | relay 5 on, neither thermostat in `heat` → relay 5 off | yes | 2023-11-18 / 0 | delete (B1 covers it) | done 2026-11-16 |
| B4 | Off on HA exit (`1700344332331`) | HA shutdown → relays 5, 1 off | yes | 11-16 / 3 | keep, modern syntax | done 2026-11-16 |
| B5 | `sensor.temperature_inside` (YAML template) | blebox, else hall sensor; `climate.heating` target sensor | yes | n/a | `float(0)` defaults, `template:` block, same id | done 2026-11-16 |
| C1-C2 | Energy Bypass ON / OFF (`1766856952753`, `1766857034184`) | PV export vs dissipater power + setpoint → relay 8 | no | live / 893, 3356 | merged into `energy_dissipater_follows_export`; off when the power meter is unavailable; runs only when relay 8 is wrong | done 2026-11-16 |
| C3 | Circulation after a draw (`hot_water_circulation`) | DI 5 → relay 4 for 12 s, ≤ 1/h | no | live | keep | decided 2026-11-16 |
| C4 | Sauna off after 2 h (`sauna_off_after_2h`) | every 5 min → sauna thermostat off after 2 h | no | live | keep | decided 2026-11-16 |
| C5 | Away (`away_mode`) | `input_boolean.away_mode` → schedules off + away preset | yes | never | keep | decided 2026-11-16 |
| C6 | Scheduler `447aa0` / `98066f` | presets by slot, workday / weekend | yes | live | keep | decided 2026-11-16 |

## Round 1 change (2026-11-16 17:25 local)

| Step | Result |
|---|---|
| Backups | `automations.yaml.2026-11-16-review`, `configuration.yaml.2026-11-16-review` on `home` |
| `check_config` | only `Integration 'map' not found`, already there before the change |
| Reloads | `automation`, `rest` OK; `rest_command.reload` 500 (`KeyError: 'rest_command'` once the key is gone, after the old service was already removed) |
| Registry | 9 automation orphans + `sensor.thermostat_expected` removed |
| API check | 9 automations, all `on`; heartbeat and burner fired after the reload |

Rollback: copy the two backups back, reload `automation`, `rest`, `rest_command`.

## Round 2 change (2026-11-16 ~17:30 local)

| Step | Result |
|---|---|
| Backups | `automations.yaml.2026-11-16-r2`, `configuration.yaml.2026-11-16-r2` on `home` |
| `check_config` | only the `map` warning |
| Reloads | `template` then `automation`, both 200 |
| Registry | B3 orphan removed; `sensor.temperature_inside` now registered (platform `template`, unique_id `temperature_inside`) |
| API check | 8 automations `on`; `sensor.temperature_inside` 19.2 = `climate.heating` current 19.2; burner fired 16:30:00 UTC after the reload |

Rollback: B3/B4 restore `automations.yaml.2026-11-16-r2`, reload `automation`; B5 restore `configuration.yaml.2026-11-16-r2`, reload `template`.

## Round 3 change (2026-11-16 17:33 local)

| Step | Result |
|---|---|
| Backup | `automations.yaml.2026-11-16-r3` on `home` |
| `check_config` | only the `map` warning |
| Reload | `automation` 200; `energy_bypass_turn_on/off` registry orphans removed |
| API check | 7 automations `on`, incl. `automation.energia_grzalka_wedlug_eksportu_pv`; relay 8 unchanged (off) |

Behaviour change: outside the 100-1600 W band a manual relay 8 switch is reverted on the next 5-min tick.

Rollback: restore `automations.yaml.2026-11-16-r3`, reload `automation`.

## Round 4: Evok leftovers (2026-11-16 17:36 local)

| Step | Result |
|---|---|
| Removed from YAML | 8 `sensor.evok_*` and 6 `binary_sensor.evok_*` REST entities, 5 REST switches to `localhost:8080` (whole `switch:` key), `solar_emergency_shutoff`, `circulation_*` and 8 `solar_*` input_numbers |
| Kept | `heater_critical` (on the dashboard), `away_mode`, `room_heat_demand`, `sauna_trend`, SystemAir `rest:` sensors |
| Backup | `configuration.yaml.2026-11-16-r4` on `home` |
| Reloads | `rest`, `input_boolean`, `input_number`, all 200 |
| Registry | 32 orphans removed (REST except `systemair_*`, `dummy_*`, `heater_hysteresis/tank_*`); `evok_data_stale` helper deleted via `DELETE /api/config/config_entries/entry/<id>` (no websocket command in 2025.9) |
| API check | no `evok_*`/`dummy_*`/solar helpers left; 7 automations `on`; thermostats, relays, SystemAir unchanged; no `localhost:8080` errors after the reload |

Rollback: restore `configuration.yaml.2026-11-16-r4`, reload `rest`, `input_boolean`, `input_number`; `evok_data_stale` would need recreating by hand (it watched a sensor that no longer exists).

## Round 5: `map:` (2026-11-16 17:41 local)

`map:` removed from `configuration.yaml` (integration no longer exists; read only at startup, so no reload). Backup `configuration.yaml.2026-11-16-r5`; `check_config` now clean. Rollback: restore the backup.

## Round 6: SystemAir sensors (2026-11-16 17:42 local)

| Change | Why |
|---|---|
| `°C` / `%` units on the 4 temperatures and RH | device class without a unit warned on every `rest` reload |
| Signed int16 conversion on registers 12107 (overheat) and 12543 (extract) | below 0 °C they would have read ~6550 °C |
| `state_class: measurement` on all 7 | long-term statistics past the 30-day recorder window |

Backup `configuration.yaml.2026-11-16-r6`; `check_config` clean; `rest` reloaded; all 7 report units, values unchanged (outdoor 7.1 °C, RH 74 %), no log warnings after the reload. Names stay English; a Polish rename was offered and not chosen. Rollback: restore the backup, reload `rest`.

## Open questions

| Question | Default if unanswered |
|---|---|
| Does the dissipater element have its own over-temperature cut-off? `input_number.heater_critical` (80 °C) is unused. | no tank limit in HA |
| Notifications (house < 16 °C, tank < 30 °C, sensor `unavailable`, igor silent)? | none exist |
| igor rule for relay 5 on HA silence? | only a clean HA shutdown turns it off (B4) |

## Core 2026.11.1 compatibility (source read 2026-11-16)

| Config | 2026.11.1 | Source |
|---|---|---|
| `sensor: - platform: template` (old `temperature_inside`) | not loaded: raises a "platform template not supported" repair and returns | `homeassistant/components/template/helpers.py` `async_setup_template_platform` |
| `template:` block (B5, current) | supported | same |
| `binary_sensor: - platform: trend` with `sensors:` (`sauna_trend`) | supported, no deprecation | `homeassistant/components/trend/binary_sensor.py` `PLATFORM_SCHEMA` |

## Deferred to after the HAOS visit

Nothing from this review.
