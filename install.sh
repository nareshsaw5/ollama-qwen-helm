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
export STRATUS_NS="${STRATUS_NS:-stratus}"

echo "==> load Ollama image into kind (${KIND_CLUSTER})"
./load-image.sh

echo "==> deploy ollama-qwen into namespace ${STRATUS_NS}"
helm upgrade --install ollama-qwen . \
  -f values-kind.yaml \
  -n "${STRATUS_NS}" --create-namespace \
  "$@"

echo "==> pull model into pod (host podman -> kubectl cp)"
OLLAMA_NAMESPACE="${STRATUS_NS}" ./pull-model.sh

node="${KIND_CLUSTER}-control-plane"
echo
echo "Ollama API (in-cluster): http://ollama-qwen.${STRATUS_NS}.svc.cluster.local:11434"
echo
echo "Port-forward:"
echo "  kubectl -n ${STRATUS_NS} port-forward svc/ollama-qwen 11434:11434"
echo
echo "Verify image on node:"
echo "  docker exec ${node} crictl images | grep ollama-qwen"
