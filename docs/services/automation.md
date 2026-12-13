# Home Automation

Devices, sensors, flows, and integrations. The local voice services (Piper, Whisper) are in [AI](ai.md).

Most services run on the **k3s-cluster** (`automation` namespace). Hyperion.ng runs on a dedicated Pi.

---

## <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/home-assistant.png" class="svc-icon"> Home Assistant

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>automation</code></em>

The central home automation hub. Integrates with hundreds of devices and services, provides dashboards, automations, and the local voice assistant pipeline. See the official [logging documentation](https://www.home-assistant.io/integrations/logger/) for log levels and troubleshooting. Supports the [Amazon Alexa Smart Home skill](https://www.home-assistant.io/integrations/alexa.smart_home/) for voice control.

Supports single sign-on through the community [OpenID Connect integration](https://github.com/christiaangoossens/hass-oidc-auth).

[:octicons-book-16: Documentation](https://www.home-assistant.io/docs/) &nbsp;·&nbsp; [:octicons-file-code-16: values.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/automation/home-assistant/values.yaml)

---

## <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/esphome.png" class="svc-icon"> ESPHome

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>automation</code></em>

Firmware builder and OTA manager for ESP8266/ESP32 microcontrollers, with single sign-on for the dashboard. Devices communicate directly with Home Assistant.

[:octicons-book-16: Documentation](https://esphome.io/) &nbsp;·&nbsp; [:octicons-file-code-16: values.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/automation/esphome/values.yaml)

---

## <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/zigbee2mqtt.png" class="svc-icon"> Zigbee2MQTT

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>automation</code></em>

Bridges the Zigbee coordinator to MQTT, with single sign-on for the web dashboard.

[:octicons-book-16: Documentation](https://www.zigbee2mqtt.io/) &nbsp;·&nbsp; [:octicons-file-code-16: values.sops.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/automation/zigbee2mqtt/values.sops.yaml)

---

## <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/mosquitto.png" class="svc-icon"> Mosquitto

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>automation</code></em>

MQTT message broker. Central message bus for all IoT devices and automation components.

[:octicons-book-16: Documentation](https://mosquitto.org/documentation/) &nbsp;·&nbsp; [:octicons-file-code-16: values.sops.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/automation/mosquitto/values.sops.yaml)

---

## <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/node-red.png" class="svc-icon"> Node-RED

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>automation</code></em>

Visual flow-based programming for automation. Used for complex multi-step automations that would be verbose in Home Assistant YAML.

The pod gets `NODERED_ADMIN_API_TOKEN` from SOPS. It is the token the MCP admin node uses to call the Admin API, so an assistant can read flows through the agentgateway; it only works when `settings.js` on the data volume has a matching `adminAuth.tokens` function.

[:octicons-book-16: Documentation](https://nodered.org/docs/) &nbsp;·&nbsp; [:octicons-file-code-16: values.sops.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/automation/node-red/values.sops.yaml)

---

## <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/n8n.png" class="svc-icon"> n8n

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>automation</code></em>

Workflow automation platform. Connects external APIs, webhooks, and services — used for integrations outside the home network scope.

[:octicons-book-16: Documentation](https://docs.n8n.io/) &nbsp;·&nbsp; [:octicons-file-code-16: values.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/automation/n8n/values.yaml)

---

## Govee2MQTT

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>automation</code></em>

Bridges Govee smart lights to MQTT, exposing them as Home Assistant entities without relying on the Govee cloud API.

[:octicons-book-16: Documentation](https://github.com/wez/govee2mqtt) &nbsp;·&nbsp; [:octicons-file-code-16: values.sops.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/automation/govee2mqtt/values.sops.yaml)

---

## <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/grocy.png" class="svc-icon"> Grocy

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>automation</code></em>

Household management: grocery tracking, chore schedules, and product inventory with barcode scanning support.

[:octicons-book-16: Documentation](https://grocy.info/) &nbsp;·&nbsp; [:octicons-file-code-16: values.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/automation/grocy/values.yaml)

---

## <img src="https://cdn.jsdelivr.net/gh/selfhst/icons/png/hyperion.png" class="svc-icon"> Hyperion.ng

<em><img src="https://cdn.simpleicons.org/raspberrypi" style="height:1em;vertical-align:middle;margin-right:4px"> rpi-z2w-hyperion · bare metal</em>

Ambient LED lighting controller. Captures screen content or applies effects to LED strips connected to the Pi, integrated with Home Assistant for scene control.

[:octicons-book-16: Documentation](https://docs.hyperion-project.org/) &nbsp;·&nbsp; [:octicons-file-code-16: values.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/homelab/external-ingress/hyperion/values.yaml)

---

## <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/wled.png" class="svc-icon"> WLED Kitchen

<em><img src="https://cdn.simpleicons.org/espressif" style="height:1em;vertical-align:middle;margin-right:4px"> wled-kitchen · bare metal</em>

WLED controller for kitchen LED strip. Provides real-time LED effects, integrates with Home Assistant via the WLED integration.

[:octicons-book-16: Documentation](https://kno.wled.ge/) &nbsp;·&nbsp; [:octicons-file-code-16: values.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/homelab/external-ingress/wled-kitchen/values.yaml)
