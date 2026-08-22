#!/usr/bin/env bash
# load-image.sh — pull Ollama with podman/docker and import into a kind cluster.
#
# kind + podman cannot always pull from docker.io (TLS cipher errors on the node).
# Pull on the host, then load into kind as localhost/ollama-qwen:local.
#
# Usage:
#   chmod +x load-image.sh
#   ./load-image.sh
#   helm upgrade --install ollama-qwen . -f values-kind.yaml -n stratus --create-namespace

set -euo pipefail

LOCAL_REF="localhost/ollama-qwen:local"
TAG="${OLLAMA_TAG:-latest}"
MIRRORS=(
  "registry1-docker-io.repo.cci.nokia.net/ollama/ollama:${TAG}"
  "docker.io/ollama/ollama:${TAG}"
)

if command -v podman >/dev/null 2>&1; then
  ENGINE=podman
elif command -v docker >/dev/null 2>&1; then
  ENGINE=docker
else
  echo "error: need podman or docker on PATH" >&2
  exit 1
fi

if ! command -v kind >/dev/null 2>&1; then
  echo "error: kind not found" >&2
  exit 1
fi

cluster="${KIND_CLUSTER:-nm-kind}"
if ! kind get clusters 2>/dev/null | grep -qx "$cluster"; then
  echo "error: kind cluster '${cluster}' not found (set KIND_CLUSTER if needed)" >&2
  exit 1
fi

upstream=""
for ref in "${MIRRORS[@]}"; do
  echo "==> trying ${ref}" >&2
  if $ENGINE pull "$ref" >&2; then
    upstream="$ref"
    break
  fi
done

if [[ -z "$upstream" ]]; then
  echo "error: could not pull Ollama from any configured registry" >&2
  exit 1
fi
echo "==> tagging ${upstream} -> ${LOCAL_REF}"
$ENGINE tag "$upstream" "$LOCAL_REF"

tmpdir="$(mktemp -d)"
trap 'rm -rf "$tmpdir"' EXIT
tar="${tmpdir}/ollama-qwen.tar"

echo "==> kind load image-archive ${LOCAL_REF} (cluster=${cluster})"
$ENGINE save -o "$tar" "$LOCAL_REF"
kind load image-archive "$tar" --name "$cluster"

node="${cluster}-control-plane"
echo
echo "Verify on kind node:"
echo "  docker exec ${node} crictl images | grep ollama-qwen"
echo "  # or: podman exec ${node} crictl images | grep ollama-qwen"
echo
echo "Deploy:"
echo "  ./install.sh"
echo "  # or: helm upgrade --install ollama-qwen . -f values-kind.yaml -n stratus --create-namespace"
