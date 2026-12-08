#!/usr/bin/env bash
# Installs the crc binary into CRC_BIN_DIR. Does not run `crc setup` or `crc start`.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../config/crc.env
source "${SCRIPT_DIR}/../config/crc.env"

ARCHIVE="crc-linux-amd64.tar.xz"
TARGET="${CRC_BIN_DIR}/crc"

if [[ -x "${TARGET}" && "${1:-}" != "--force" ]]; then
  echo "crc already installed at ${TARGET}: $("${TARGET}" version | head -n1)"
  echo "Re-run with --force to reinstall."
  exit 0
fi

WORK_DIR="$(mktemp -d)"
trap 'rm -rf "${WORK_DIR}"' EXIT

echo "Downloading ${ARCHIVE} and checksums from ${CRC_DOWNLOAD_BASE}"
curl -fsSL -o "${WORK_DIR}/${ARCHIVE}" "${CRC_DOWNLOAD_BASE}/${ARCHIVE}"
curl -fsSL -o "${WORK_DIR}/sha256sum.txt" "${CRC_DOWNLOAD_BASE}/sha256sum.txt"

echo "Verifying checksum"
(cd "${WORK_DIR}" && grep " ${ARCHIVE}\$" sha256sum.txt | sha256sum -c -)

tar -xJf "${WORK_DIR}/${ARCHIVE}" -C "${WORK_DIR}"
CRC_SRC="$(find "${WORK_DIR}" -type f -name crc -perm -u+x | head -n1)"
if [[ -z "${CRC_SRC}" ]]; then
  echo "crc binary not found in archive" >&2
  exit 1
fi

mkdir -p "${CRC_BIN_DIR}"
install -m 0755 "${CRC_SRC}" "${TARGET}"
echo "Installed: $("${TARGET}" version | head -n1)"
echo "Ensure ${CRC_BIN_DIR} is on your PATH."
