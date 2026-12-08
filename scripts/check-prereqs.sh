#!/usr/bin/env bash
# Read-only preflight for running CRC. Exits non-zero if any required check fails.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../config/crc.env
source "${SCRIPT_DIR}/../config/crc.env"

FAILED=0
pass() { printf 'PASS  %s\n' "$1"; }
warn() { printf 'WARN  %s\n' "$1"; }
fail() { printf 'FAIL  %s\n' "$1"; FAILED=1; }

if grep -qE '(vmx|svm)' /proc/cpuinfo; then
  pass "CPU virtualization flags present"
else
  fail "CPU virtualization (vmx/svm) not found; enable it in firmware"
fi

if [[ -r /dev/kvm && -w /dev/kvm ]]; then
  pass "/dev/kvm is accessible"
else
  fail "/dev/kvm missing or not writable (check kvm module and group membership)"
fi

PHYSICAL_CORES="$(lscpu -p=CORE,SOCKET | grep -v '^#' | sort -u | wc -l)"
if (( PHYSICAL_CORES >= 4 )); then
  pass "Physical CPU cores: ${PHYSICAL_CORES} (minimum 4)"
else
  fail "Physical CPU cores: ${PHYSICAL_CORES} (minimum 4)"
fi
if (( PHYSICAL_CORES < CRC_CPUS )); then
  warn "Host has ${PHYSICAL_CORES} physical cores, fewer than configured CRC_CPUS=${CRC_CPUS}"
fi

if systemctl is-active --quiet libvirtd; then
  pass "libvirtd is active"
else
  fail "libvirtd is not active (systemctl enable --now libvirtd)"
fi

if systemctl is-active --quiet NetworkManager; then
  pass "NetworkManager is active"
else
  fail "NetworkManager is not active"
fi

if [[ " $(id -nG) " == *" libvirt "* ]]; then
  pass "Current user is in the libvirt group"
else
  warn "Current user is not in the libvirt group; crc setup may fail"
fi

MEM_AVAILABLE_MIB="$(awk '/^MemAvailable:/ {print int($2/1024)}' /proc/meminfo)"
if (( MEM_AVAILABLE_MIB >= CRC_MEMORY_MIB )); then
  pass "Available memory ${MEM_AVAILABLE_MIB} MiB >= configured ${CRC_MEMORY_MIB} MiB"
else
  fail "Available memory ${MEM_AVAILABLE_MIB} MiB < configured ${CRC_MEMORY_MIB} MiB"
fi

DISK_FREE_GIB="$(df -P -BG "${HOME}" | awk 'NR==2 {gsub("G","",$4); print $4}')"
if (( DISK_FREE_GIB >= CRC_DISK_GIB )); then
  pass "Free disk in \$HOME ${DISK_FREE_GIB} GiB >= configured ${CRC_DISK_GIB} GiB"
else
  fail "Free disk in \$HOME ${DISK_FREE_GIB} GiB < configured ${CRC_DISK_GIB} GiB"
fi

if [[ -f "${CRC_PULL_SECRET_FILE}" ]]; then
  pass "Pull secret present at ${CRC_PULL_SECRET_FILE}"
else
  fail "Pull secret missing at ${CRC_PULL_SECRET_FILE}"
fi

if [[ -x "${CRC_BIN_DIR}/crc" ]] || command -v crc >/dev/null 2>&1; then
  pass "crc binary found"
else
  warn "crc binary not found; run scripts/install-crc.sh"
fi

exit "${FAILED}"
