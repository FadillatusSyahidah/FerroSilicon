#!/usr/bin/env bash

set -euo pipefail
trap 'echo "[MKCERT ERROR] line $LINENO"; exit 1' ERR

STACK_DEFAULT_DOMAIN="${STACK_DEFAULT_DOMAIN:-}"
STACK_HOME="${STACK_HOME:-}"
STACK_TLS_DIR="${STACK_HOME}/etc/ssl"

if [[ -z "${STACK_HOME}" || -z "${STACK_DEFAULT_DOMAIN}" ]]; then
  echo "STACK_HOME and STACK_DEFAULT_DOMAIN must be set in the environment." >&2
  exit 1
fi

if ! command -v mkcert >/dev/null 2>&1 && [[ -x "/opt/homebrew/bin/mkcert" ]]; then
  export PATH="/opt/homebrew/bin:${PATH}"
fi

if ! command -v mkcert >/dev/null 2>&1; then
  echo "mkcert binary not found in PATH." >&2
  exit 1
fi

mkdir -p "${STACK_TLS_DIR}"
previous_umask="$(umask)"
umask 077

mkcert -install
mkcert \
  -cert-file "${STACK_TLS_DIR}/${STACK_DEFAULT_DOMAIN}.pem" \
  -key-file "${STACK_TLS_DIR}/${STACK_DEFAULT_DOMAIN}-key.pem" \
  "${STACK_DEFAULT_DOMAIN}" "*.${STACK_DEFAULT_DOMAIN}" localhost 127.0.0.1 ::1

chmod 600 "${STACK_TLS_DIR}/${STACK_DEFAULT_DOMAIN}-key.pem" "${STACK_TLS_DIR}/${STACK_DEFAULT_DOMAIN}.pem"
umask "${previous_umask}"
