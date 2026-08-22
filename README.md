# ollama-qwen-helm

Helm chart that deploys an [Ollama](https://ollama.com/) server on Kubernetes and serves the `qwen2.5:3b` model.

## kind + podman install

```bash
chmod +x install.sh load-image.sh pull-model.sh import-model.sh
./install.sh
```

Default namespace is **`stratus`** (override with `STRATUS_NS=my-ns ./install.sh`).

Manual steps:

```bash
./load-image.sh
helm upgrade --install ollama-qwen . -f values-kind.yaml -n stratus --create-namespace
OLLAMA_NAMESPACE=stratus ./pull-model.sh
```

## Service

In-cluster DNS (default `stratus` namespace):

```
http://ollama-qwen.stratus.svc.cluster.local:11434
http://ollama.stratus.svc.cluster.local:11434   # alias for LiteLLM
```

Port-forward:

```bash
kubectl -n stratus port-forward svc/ollama-qwen 11434:11434
curl http://localhost:11434/api/tags
```

## Troubleshooting

**TLS / proxy errors pulling models**

```bash
OLLAMA_NAMESPACE=stratus ./pull-model.sh
# or offline:
OLLAMA_CACHE_DIR=~/.ollama OLLAMA_NAMESPACE=stratus ./import-model.sh
```

**ImagePullBackOff**

Re-run `./load-image.sh` and deploy with `-f values-kind.yaml`.

**Empty `{"models":[]}`**

Run `./pull-model.sh` after the pod is ready.
