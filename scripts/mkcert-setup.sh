#!/usr/bin/env bash

set -euo pipefail

if [[ -z "${STACK_TLS_DIR:-}" ]]; then
  echo "STACK_TLS_DIR is undefined. Source the FerroSilicon .env before running this script."
  exit 1
fi

if [[ -z "${STACK_DEFAULT_DOMAIN:-}" ]]; then
  echo "STACK_DEFAULT_DOMAIN is undefined."
  exit 1
fi

command -v mkcert >/dev/null 2>&1 || { echo "mkcert is required but not installed."; exit 1; }

mkdir -p "${STACK_TLS_DIR}"

IFS=' ' read -r -a HOSTS <<< "${STACK_ENABLED_MKCERT_HOSTS:-${STACK_MKCERT_HOSTS:-${STACK_DEFAULT_DOMAIN} localhost 127.0.0.1}}"
if [[ "${#HOSTS[@]}" -eq 0 ]]; then
  HOSTS=("${STACK_DEFAULT_DOMAIN}" "localhost" "127.0.0.1")
fi

CERT_PATH="${STACK_TLS_DIR}/${STACK_DEFAULT_DOMAIN}.pem"
KEY_PATH="${STACK_TLS_DIR}/${STACK_DEFAULT_DOMAIN}-key.pem"

echo "Installing mkcert root CA (if required)"
mkcert -install

echo "Generating certificate for: ${HOSTS[*]}"
mkcert -cert-file "${CERT_PATH}" -key-file "${KEY_PATH}" "${HOSTS[@]}"

echo "TLS assets ready:"
echo "  Certificate: ${CERT_PATH}"
echo "  Key        : ${KEY_PATH}"
