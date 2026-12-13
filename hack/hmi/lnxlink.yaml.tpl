# hmi-apply fills in the MQTT login (empty = anonymous) and writes /var/lib/lnxlink/lnxlink.yaml.
mqtt:
  transport: "mqtt"
  prefix: "lnxlink"
  clientId: "hmi"
  server: "192.168.20.4"
  port: 1883
  auth:
    user: "@MQTT_USER@"
    pass: "@MQTT_PASSWORD@"
    tls: false
  discovery:
    enabled: true
    prefix: "homeassistant"
  lwt:
    enabled: true
    qos: 1
  clear_on_off: true
update_interval: 10
update_on_change: false
modules:
  - brightness
  - bash
  - systemd
  - restart
  - shutdown
custom_modules:
exclude:
settings:
  systemd:
    - kiosk.service
  bash:
    allow_any_command: false
    expose:
      - name: Screen
        type: switch
        icon: mdi:monitor
        command: /usr/local/bin/hmi-screen state
        command_on: /usr/local/bin/hmi-screen on
        command_off: /usr/local/bin/hmi-screen off
      - name: Page
        type: sensor
        icon: mdi:monitor-eye
        command: cat /run/hmi-probe/state 2>/dev/null || echo unknown
      - name: Fan
        type: select
        icon: mdi:fan
        options: [quiet, normal, cool]
        command: /usr/local/bin/hmi-fan state
        command_select: sudo -n /usr/local/bin/hmi-fan {option}
      - name: CPU temperature
        type: sensor
        unit: "°C"
        device_class: temperature
        state_class: measurement
        command: awk '{printf "%.1f", $1 / 1000}' /sys/class/thermal/thermal_zone0/temp
      - name: Reload panel
        type: button
        icon: mdi:reload
        command: systemctl restart kiosk.service
