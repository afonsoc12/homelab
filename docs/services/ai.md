# AI

Local language models, voice services, and the gateway that gives AI assistants access to the homelab.

All services run on the **k3s-cluster** (`ai` namespace). Model inference runs on the OCI node (`k3s-oci-m3`) and is CPU only.

---

## <img src="https://llama-swap.ai/static/img/logo-192.png?v=30cd542b944b" class="svc-icon"> llama-swap

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>ai</code></em>

CPU-only model server built on [llama.cpp](https://github.com/ggml-org/llama.cpp). Starts a model on its first request and unloads it after 15 idle minutes, so unused models cost no RAM. Home Assistant and agentgateway call its OpenAI-compatible API inside the cluster. Its built-in UI (model list, logs, playground) is at `llama.local`, behind the Authentik proxy and admin-only, because llama-swap has no OIDC or login of its own. Current model: DeepSeek R1 Distill Qwen 1.5B (abliterated, Q4_K_M).

Every model file is checked against a pinned SHA256 on **every** pod start, from a Hugging Face URL pinned to a commit hash. A mismatch stops the pod. `scripts/verify_ai_pins.py --online` re-checks the model hashes against Hugging Face and runs in CI. See [Adding an LLM model](../runbooks/adding-llm-model.md).

[:octicons-book-16: Documentation](https://github.com/mostlygeek/llama-swap) &nbsp;·&nbsp; [:octicons-file-code-16: values.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/ai/llama-swap/values.yaml)

---

## <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/model-context-protocol.png" class="svc-icon"> Agentgateway

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>ai</code></em>

Single endpoint at `ai.local` (formerly `mcp.local`, which still works during the move) that gives AI assistants access to Home Assistant and Grafana through the [Model Context Protocol](https://modelcontextprotocol.io/), and serves the LLM API. Admins only. Sign-in uses Authentik. Reachable on the LAN only. MCP servers are managed in `terraform/agentgateway` and stored in Postgres, along with anything added in the portal. `/mcp` is the MCP endpoint; the rest of the host is the agentgateway portal, behind its own admin-only Authentik login. Grafana access is read-only.

It also serves an **LLM API** on the same host (`/v1/chat/completions` for OpenAI clients, `/v1/messages` for Claude Code and other Anthropic clients). Clients send a bearer key (`LLM_CLIENT_API_KEY` in the values file). Only configured models can be used: `deepseek-r1-1.5b` (local, via llama-swap, defined in the config file) and the OpenRouter free models `nemotron-ultra-free`, `glm-5.3-free`, `muse-ember-free`, `gemma-4-31b-free` and `openrouter-free`, plus `free-best`, which fails over between them. The OpenRouter provider, those models and `free-best` are managed by `terraform/agentgateway` so they are editable in the portal; the OpenRouter key is `OPENROUTER_API_KEY` in the values file. Free models run on OpenRouter, not on the cluster, and are rate limited (a busy model answers 429; use `free-best` or `openrouter-free`).

The portal's Chat Playground uses its own virtual key (also managed by Terraform), so it does not share the key used by Claude Code and Home Assistant.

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
