# AI

Local language models, voice services, and the gateway that gives AI assistants access to the homelab.

All services run on the **k3s-cluster** (`ai` namespace). Model inference runs on the OCI node (`k3s-oci-m3`) and is CPU only.

---

## <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/open-webui.png" class="svc-icon"> Open WebUI

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>ai</code></em>

Chat front end for the local models. Sign-in is Authentik only (admins only); there are no local accounts and no self-registration. Telemetry, update checks and Hugging Face downloads are off. Talks to llama-swap directly.

[:octicons-book-16: Documentation](https://docs.openwebui.com/) &nbsp;·&nbsp; [:octicons-file-code-16: values.sops.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/ai/open-webui/values.sops.yaml)

---

## llama-swap

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>ai</code></em>

CPU-only model server built on [llama.cpp](https://github.com/ggml-org/llama.cpp). Starts a model on its first request and unloads it after 15 idle minutes, so unused models cost no RAM. It serves an OpenAI-compatible API inside the cluster only; a NetworkPolicy allows just Open WebUI and agentgateway. Current model: DeepSeek R1 Distill Qwen 1.5B (abliterated, Q4_K_M).

Every model file is checked against a pinned SHA256 on **every** pod start, from a Hugging Face URL pinned to a commit hash. A mismatch stops the pod. Images are pinned by digest. `scripts/verify_ai_pins.py --online` re-checks every pin against its source and runs in CI. See [Adding an LLM model](../runbooks/adding-llm-model.md).

[:octicons-book-16: Documentation](https://github.com/mostlygeek/llama-swap) &nbsp;·&nbsp; [:octicons-file-code-16: values.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/ai/llama-swap/values.yaml)

---

## <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/model-context-protocol.png" class="svc-icon"> Agentgateway

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>ai</code></em>

Single endpoint that gives AI assistants access to Home Assistant and Grafana through the [Model Context Protocol](https://modelcontextprotocol.io/). Admins only. Sign-in uses Authentik. Reachable on the LAN only. MCP servers are managed in `terraform/agentgateway` and stored in Postgres, along with anything added in the portal. `/mcp` is the MCP endpoint; the rest of the host is the agentgateway portal, behind its own admin-only Authentik login. Grafana access is read-only.

[:octicons-book-16: Documentation](https://agentgateway.dev/docs/standalone/latest/) &nbsp;·&nbsp; [:octicons-file-code-16: values.sops.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/ai/agentgateway/values.sops.yaml)

---

## Piper

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>ai</code></em>

Local text-to-speech engine. Generates natural-sounding voice output for Home Assistant notifications without sending data to the cloud.

[:octicons-book-16: Documentation](https://github.com/rhasspy/piper) &nbsp;·&nbsp; [:octicons-file-code-16: values.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/ai/piper/values.yaml)

---

## <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/web-whisper.png" class="svc-icon"> Whisper

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>ai</code></em>

Local speech-to-text powered by OpenAI Whisper. Used for the Home Assistant local voice assistant pipeline.

[:octicons-book-16: Documentation](https://github.com/openai/whisper) &nbsp;·&nbsp; [:octicons-file-code-16: values.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/ai/whisper/values.yaml)
