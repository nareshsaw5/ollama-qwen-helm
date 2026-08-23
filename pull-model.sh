#!/usr/bin/env bash
# pull-model.sh — pull qwen on the host and copy into the kind pod.
#
# Corporate TLS/proxy often breaks pulls inside containers. This script prefers:
#   1) Reusing ~/.ollama if the model is already on host Ollama
#   2) Host `ollama` CLI with an isolated OLLAMA_HOME (uses host CA trust)
#   3) Podman container with the host CA bundle mounted
#
# Usage:
#   ./pull-model.sh
#   OLLAMA_MODEL=qwen2.5:3b ./pull-model.sh
#
# Offline fallback:
#   OLLAMA_CACHE_DIR=/root/.ollama ./import-model.sh

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${ROOT}/lib/common.sh"

MODEL="${OLLAMA_MODEL:-qwen2.5:3b}"
NAMESPACE="${OLLAMA_NAMESPACE:-${STRATUS_NS:-platform}}"
RELEASE="${OLLAMA_RELEASE:-ollama-qwen}"
POD="${OLLAMA_POD:-${RELEASE}-0}"
LOCAL_REF="${OLLAMA_IMAGE:-localhost/ollama-qwen:local}"
PULL_PORT="${OLLAMA_PULL_PORT:-11435}"
HOST_PULL_PORT="${OLLAMA_HOST_PULL_PORT:-11436}"
HOST_CACHE="${OLLAMA_CACHE_DIR:-${HOME}/.ollama}"

if command -v podman >/dev/null 2>&1; then
  ENGINE=podman
elif command -v docker >/dev/null 2>&1; then
  ENGINE=docker
else
  ENGINE=""
fi

find_ca_bundle() {
  if [[ -n "${OLLAMA_CA_BUNDLE:-}" && -f "${OLLAMA_CA_BUNDLE}" ]]; then
    echo "${OLLAMA_CA_BUNDLE}"
    return 0
  fi
  local f
  for f in \
    /etc/pki/tls/certs/ca-bundle.crt \
    /etc/ssl/certs/ca-certificates.crt \
    /etc/pki/ca-trust/extracted/pem/tls-ca-bundle.pem; do
    if [[ -f "$f" ]]; then
      echo "$f"
      return 0
    fi
  done
  return 1
}

echo "==> waiting for pod/${POD} in ${NAMESPACE}"
kubectl -n "$NAMESPACE" wait --for=condition=ready "pod/${POD}" --timeout=300s

if kubectl -n "$NAMESPACE" exec "$POD" -- ollama list 2>/dev/null | grep -qF "$MODEL"; then
  echo "==> model ${MODEL} already present in pod"
  kubectl -n "$NAMESPACE" exec "$POD" -- ollama list
  exit 0
fi

cache="$(mktemp -d)"
trap 'rm -rf "$cache"' EXIT

verify_cache() {
  local blobs="${cache}/models/blobs"
  if [[ ! -d "$blobs" ]] || [[ -z "$(find "$blobs" -type f 2>/dev/null | head -1)" ]]; then
    echo "error: model cache is empty at ${cache}" >&2
    echo "hint: if the model exists on the host, run:" >&2
    echo "  OLLAMA_CACHE_DIR=${HOST_CACHE} ./import-model.sh" >&2
    return 1
  fi
  echo "==> cache ready ($(find "$blobs" -type f | wc -l) blob files)" >&2
}

copy_host_cache() {
  local src="$1"
  if [[ ! -d "${src}/models/blobs" ]]; then
    return 1
  fi
  echo "==> copying existing cache from ${src}" >&2
  cp -a "${src}/." "${cache}/"
  verify_cache
}

reuse_host_cache_if_present() {
  if [[ ! -d "${HOST_CACHE}/models/blobs" ]]; then
    return 1
  fi
  if command -v ollama >/dev/null 2>&1 && ollama list 2>/dev/null | grep -qF "$MODEL"; then
    copy_host_cache "${HOST_CACHE}"
    return 0
  fi
  return 1
}

pull_via_host_ollama() {
  command -v ollama >/dev/null 2>&1 || return 1

  local server_pid=""
  cleanup() {
    if [[ -n "$server_pid" ]]; then
      kill "$server_pid" 2>/dev/null || true
      wait "$server_pid" 2>/dev/null || true
    fi
  }

  echo "==> pulling via host ollama CLI (isolated cache, port ${HOST_PULL_PORT})" >&2
  trap cleanup RETURN

  OLLAMA_HOME="${cache}" OLLAMA_HOST="127.0.0.1:${HOST_PULL_PORT}" OLLAMA_NO_CLOUD=1 \
    ollama serve >/dev/null 2>&1 &
  server_pid=$!

  local i
  for i in $(seq 1 120); do
    if OLLAMA_HOST="127.0.0.1:${HOST_PULL_PORT}" ollama list >/dev/null 2>&1; then
      break
    fi
    sleep 1
  done

  OLLAMA_HOST="127.0.0.1:${HOST_PULL_PORT}" ollama pull "$MODEL"
  OLLAMA_HOST="127.0.0.1:${HOST_PULL_PORT}" ollama list | grep -qF "$MODEL"
  cleanup
  trap - RETURN
  verify_cache
}

pull_via_container() {
  [[ -n "$ENGINE" ]] || return 1

  local -a run_args=(
    run --rm
    --entrypoint /bin/sh
    -v "${cache}:/root/.ollama"
    -e MODEL="$MODEL"
    -e OLLAMA_NO_CLOUD=1
    -e "OLLAMA_HOST=127.0.0.1:${PULL_PORT}"
  )

  local ca
  if ca="$(find_ca_bundle)"; then
    echo "==> mounting host CA bundle: ${ca}" >&2
    run_args+=(
      -v "${ca}:/etc/ssl/certs/ollama-ca-bundle.crt:ro"
      -e SSL_CERT_FILE=/etc/ssl/certs/ollama-ca-bundle.crt
    )
  fi

  if [[ "${OLLAMA_USE_HOST_PROXY:-0}" == "1" ]]; then
    echo "==> using host proxy settings inside pull container" >&2
  else
    echo "==> clearing HTTP(S)_PROXY inside pull container" >&2
    run_args+=(
      -e HTTP_PROXY=
      -e HTTPS_PROXY=
      -e http_proxy=
      -e https_proxy=
      -e NO_PROXY=registry.ollama.ai,ollama.com,localhost,127.0.0.1
    )
  fi

  if [[ "${OLLAMA_NETWORK_HOST:-0}" == "1" ]]; then
    echo "==> warning: --network host can write to the host ~/.ollama on :11434" >&2
    run_args+=(--network host)
  fi

  run_args+=(
    "$LOCAL_REF"
    -c "set -e
ollama serve &
server_pid=\$!
until ollama list >/dev/null 2>&1; do sleep 1; done
echo pulling \"\$MODEL\" >&2
ollama pull \"\$MODEL\"
ollama list | grep -qF \"\$MODEL\"
kill \"\$server_pid\" 2>/dev/null || true
wait \"\$server_pid\" 2>/dev/null || true"
  )

  echo "==> pulling in ${ENGINE} container (port ${PULL_PORT})" >&2
  "${ENGINE}" "${run_args[@]}"
  verify_cache
}

pulled=false
if reuse_host_cache_if_present; then
  pulled=true
elif pull_via_host_ollama; then
  pulled=true
elif pull_via_container; then
  pulled=true
fi

if [[ "$pulled" != true ]]; then
  echo "error: could not pull or reuse ${MODEL}" >&2
  echo "hint: pull on the host, then import:" >&2
  echo "  ollama pull ${MODEL}" >&2
  echo "  OLLAMA_CACHE_DIR=${HOST_CACHE} ./import-model.sh" >&2
  exit 1
fi

echo "==> copying model cache into pod/${POD}"
copy_cache_into_pod "${cache}"
restart_ollama_pod
verify_model_in_pod
