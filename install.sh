#!/usr/bin/env bash
# install.sh — load Ollama into kind (podman) and deploy the chart.
#
# Usage:
#   chmod +x install.sh load-image.sh
#   ./install.sh
#   KIND_CLUSTER=nm-kind ./install.sh

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

export KIND_CLUSTER="${KIND_CLUSTER:-nm-kind}"

echo "==> load Ollama image into kind (${KIND_CLUSTER})"
./load-image.sh

echo "==> deploy ollama-qwen"
helm upgrade --install ollama-qwen . \
  -f values-kind.yaml \
  -n ollama --create-namespace \
  "$@"

node="${KIND_CLUSTER}-control-plane"
echo
echo "Ollama API (in-cluster): http://ollama-qwen.ollama.svc.cluster.local:11434"
echo
echo "Port-forward:"
echo "  kubectl -n ollama port-forward svc/ollama-qwen 11434:11434"
echo
echo "Verify image on node:"
echo "  docker exec ${node} crictl images | grep ollama-qwen"
