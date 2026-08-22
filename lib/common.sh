#!/usr/bin/env bash
# Shared helpers for pull-model.sh and import-model.sh

wait_for_pod_ready() {
  local timeout="${1:-300}"
  kubectl -n "$NAMESPACE" wait --for=condition=ready "pod/${POD}" --timeout="${timeout}s"
}

ollama_exec() {
  kubectl -n "$NAMESPACE" exec "$POD" -- "$@"
}

wait_for_ollama_api() {
  echo "==> waiting for Ollama API in pod/${POD}" >&2
  local i
  for i in $(seq 1 60); do
    if ollama_exec ollama list >/dev/null 2>&1; then
      return 0
    fi
    sleep 3
  done
  echo "error: Ollama API did not become ready" >&2
  return 1
}

restart_ollama_pod() {
  echo "==> restart pod so Ollama rescans model cache"
  kubectl -n "$NAMESPACE" delete pod "$POD" --wait=true --timeout=180s

  local i
  for i in $(seq 1 120); do
    if kubectl -n "$NAMESPACE" get pod "$POD" >/dev/null 2>&1; then
      break
    fi
    sleep 1
  done

  wait_for_pod_ready 300
  wait_for_ollama_api
}

verify_model_in_pod() {
  echo "==> verify model in pod"
  local i
  for i in $(seq 1 30); do
    if ollama_exec ollama list 2>/dev/null | grep -qF "$MODEL"; then
      ollama_exec ollama list
      return 0
    fi
    sleep 3
  done

  echo "error: ${MODEL} not visible after import" >&2
  ollama_exec ls -la /root/.ollama/models/blobs 2>/dev/null || true
  ollama_exec ollama list 2>/dev/null || true
  return 1
}

copy_cache_into_pod() {
  local src="$1"
  echo "==> copying ${src} into pod/${POD}:/root/.ollama/"
  kubectl -n "$NAMESPACE" exec "$POD" -- mkdir -p /root/.ollama
  kubectl -n "$NAMESPACE" cp "${src}/." "${NAMESPACE}/${POD}:/root/.ollama/"
}
