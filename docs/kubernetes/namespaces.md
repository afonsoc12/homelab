# Namespaces

## Namespace Overview

| Namespace | Purpose |
|-----------|---------|
| `addons` | Cluster infrastructure (ArgoCD, cert-manager, MetalLB, Reflector, Airflow) |
| `ai` | Local LLMs (llama-swap), voice services (Piper, Whisper) and the agentgateway MCP gateway |
| `automation` | Home automation stack |
| `databases` | Shared database services |
| `devops` | Self-hosted Git forge (Forgejo), CI/CD runners and Coder dev environments |
| `freelance` | Freelance business apps |
| `homelab` | Self-hosted productivity and media apps |
| `ingress` | External access layer |
| `kube-system` | Cluster DNS (CoreDNS, managed by ArgoCD; the k3s-packaged one is disabled) |
| `longhorn-system` | Distributed storage |
| `monitoring` | Observability stack |
| `sandbox` | Experimental apps (not production) |

For the full service catalogue see [services](../services/index.md).
