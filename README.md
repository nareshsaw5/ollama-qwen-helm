# ollama-qwen-helm

Helm chart that deploys an [Ollama](https://ollama.com/) server on Kubernetes and pre-pulls the `qwen2.5:3b` model.

## kind + podman (recommended)

kind nodes often cannot pull from `docker.io` (`tls: server chose an unconfigured cipher suite`). Pull on the host with podman, load into kind, then deploy with a local image reference.

```bash
chmod +x install.sh load-image.sh
./install.sh
```

Default kind cluster name is `nm-kind` (same as `stratus/helm`). Override if needed:

```bash
KIND_CLUSTER=my-kind ./install.sh
```

Manual steps:

```bash
./load-image.sh
helm upgrade --install ollama-qwen . -f values-kind.yaml -n ollama --create-namespace
```

After install, access from your machine:

```bash
kubectl -n ollama port-forward svc/ollama-qwen 11434:11434
curl http://localhost:11434/api/tags
```

In-cluster DNS:

```
http://ollama-qwen.ollama.svc.cluster.local:11434
```

## Other clusters (mirror registry)

If the cluster can reach the Docker Hub mirror but not `docker.io`:

```bash
helm upgrade --install ollama-qwen . \
  -f values-mirror.yaml \
  -n ollama --create-namespace
```

## Service

ClusterIP on port `11434` by default. For NodePort:

```bash
helm upgrade --install ollama-qwen . -f values-kind.yaml \
  --set service.type=NodePort \
  -n ollama --create-namespace
```

## Configuration

| Value | kind default | Description |
|-------|--------------|-------------|
| `image.fullImage` | `localhost/ollama-qwen:local` | Preloaded image on kind node |
| `image.pullPolicy` | `Never` | Do not pull from a registry |
| `model` | `qwen2.5:3b` | Model pulled on first startup |
| `service.port` | `11434` | Service port |
| `persistence.storage` | `5Gi` | PVC for `/root/.ollama` |
| `gpu.enabled` | `false` | Request NVIDIA GPU |

## Troubleshooting

**ImagePullBackOff on `docker.io/ollama/ollama`**

You deployed without `values-kind.yaml`. Re-run `./install.sh` or add `-f values-kind.yaml`.

**Pod stuck starting (model download)**

First startup pulls `qwen2.5:3b` inside the pod; check logs:

```bash
kubectl -n ollama logs -f statefulset/ollama-qwen
```

**Verify image loaded into kind**

```bash
docker exec nm-kind-control-plane crictl images | grep ollama-qwen
```
