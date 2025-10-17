#!/usr/bin/env bash

set -euo pipefail

STACK_DEFAULT_DOMAIN="${STACK_DEFAULT_DOMAIN:-}"
STACK_HOME="${STACK_HOME:-}"
STACK_TLS_DIR="${STACK_HOME}/etc/ssl"

if [[ -z "${STACK_HOME}" || -z "${STACK_DEFAULT_DOMAIN}" ]]; then
  echo "STACK_HOME and STACK_DEFAULT_DOMAIN must be set in the environment." >&2
  exit 1
fi

mkdir -p "${STACK_TLS_DIR}"

mkcert -install
mkcert -cert-file "${STACK_TLS_DIR}/${STACK_DEFAULT_DOMAIN}.pem"        -key-file "${STACK_TLS_DIR}/${STACK_DEFAULT_DOMAIN}-key.pem"        "${STACK_DEFAULT_DOMAIN}" "*.${STACK_DEFAULT_DOMAIN}" localhost 127.0.0.1 ::1

chmod 600 "${STACK_TLS_DIR}/${STACK_DEFAULT_DOMAIN}-key.pem" "${STACK_TLS_DIR}/${STACK_DEFAULT_DOMAIN}.pem"
