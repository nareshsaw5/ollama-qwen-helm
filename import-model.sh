#!/usr/bin/env bash
# import-model.sh — copy a pre-downloaded Ollama model cache into the pod.
#
# Use when online pull fails (TLS / proxy). On a machine with working access:
#   ollama pull qwen2.5:3b
# Then copy ~/.ollama to this host and run:
#   OLLAMA_CACHE_DIR=/root/.ollama ./import-model.sh
#
# Usage:
#   OLLAMA_CACHE_DIR=/path/to/.ollama ./import-model.sh

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${ROOT}/lib/common.sh"

MODEL="${OLLAMA_MODEL:-qwen2.5:3b}"
NAMESPACE="${OLLAMA_NAMESPACE:-${STRATUS_NS:-stratus}}"
RELEASE="${OLLAMA_RELEASE:-ollama-qwen}"
POD="${OLLAMA_POD:-${RELEASE}-0}"
CACHE_DIR="${OLLAMA_CACHE_DIR:-${HOME}/.ollama}"

if [[ ! -d "$CACHE_DIR" ]]; then
  echo "error: cache dir not found: ${CACHE_DIR}" >&2
  echo "set OLLAMA_CACHE_DIR to a directory containing models/blobs/" >&2
  exit 1
fi

if [[ ! -d "${CACHE_DIR}/models/blobs" ]] && [[ ! -d "${CACHE_DIR}/blobs" ]]; then
  echo "error: ${CACHE_DIR} does not look like an Ollama cache (missing models/blobs/)" >&2
  exit 1
fi

echo "==> waiting for pod/${POD} in ${NAMESPACE}"
wait_for_pod_ready 300

copy_cache_into_pod "${CACHE_DIR}"
restart_ollama_pod
verify_model_in_pod
