# ollama-qwen-helm

Helm chart that deploys an [Ollama](https://ollama.com/) server on Kubernetes and serves the `qwen2.5:3b` model.

## kind + Podman install

```bash
chmod +x install.sh load-image.sh pull-model.sh import-model.sh
./install.sh
```

Default namespace is **`platform`** (override with `STRATUS_NS=my-ns ./install.sh`).

Manual steps:

```bash
./load-image.sh
helm upgrade --install ollama-qwen . -f values-kind.yaml -n platform --create-namespace
OLLAMA_NAMESPACE=platform ./pull-model.sh
```

## Usage

In-cluster API endpoint:

```text
http://ollama-qwen.platform.svc.cluster.local:11434
http://ollama.platform.svc.cluster.local:11434   # alias for LiteLLM
```

Port-forward for local access and test the API:

```bash
kubectl -n platform port-forward svc/ollama-qwen 11434:11434
curl http://localhost:11434/api/tags
```

Send a prompt:

```bash
curl http://localhost:11434/api/generate -H "Content-Type: application/json" -d '{"model":"qwen2.5:3b","prompt":"Explain Kubernetes in one paragraph","stream":false}'
```

## Troubleshooting

**TLS / proxy errors pulling models**

```bash
OLLAMA_NAMESPACE=platform ./pull-model.sh
# or offline:
OLLAMA_CACHE_DIR=~/.ollama OLLAMA_NAMESPACE=platform ./import-model.sh
```

**ImagePullBackOff**

Re-run `./load-image.sh` and deploy with `-f values-kind.yaml`.

**Empty `{"models":[]}`**

Run `./pull-model.sh` after the pod is ready.
