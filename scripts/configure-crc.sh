#!/usr/bin/env bash
# Applies the settings in config/crc.env with `crc config set`.
# Run after install-crc.sh and before `crc setup`.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../config/crc.env
source "${SCRIPT_DIR}/../config/crc.env"

CRC="$(command -v crc || true)"
CRC="${CRC:-${CRC_BIN_DIR}/crc}"
if [[ ! -x "${CRC}" ]]; then
  echo "crc not found; run scripts/install-crc.sh first" >&2
  exit 1
fi

"${CRC}" config set preset "${CRC_PRESET}"
"${CRC}" config set cpus "${CRC_CPUS}"
"${CRC}" config set memory "${CRC_MEMORY_MIB}"
"${CRC}" config set disk-size "${CRC_DISK_GIB}"

if [[ -f "${CRC_PULL_SECRET_FILE}" ]]; then
  "${CRC}" config set pull-secret-file "${CRC_PULL_SECRET_FILE}"
else
  echo "Pull secret not found at ${CRC_PULL_SECRET_FILE}; skipping pull-secret-file." >&2
  echo "Download it from https://console.redhat.com/openshift/create/local and save it there." >&2
fi

"${CRC}" config view
