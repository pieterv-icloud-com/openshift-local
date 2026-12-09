#!/usr/bin/env bash
# Creates the Lima guest for CRC if needed, starts it, and copies the pull secret into it.
# Run on the host. Afterwards, run the other scripts inside the guest with `limactl shell`.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
# shellcheck source=../config/crc.env
source "${REPO_DIR}/config/crc.env"

TEMPLATE="${REPO_DIR}/lima/openshift-local.yaml"
EXISTING="$(limactl list --format '{{.Name}}')"

if ! grep -qx "${LIMA_INSTANCE}" <<<"${EXISTING}"; then
  limactl create --name "${LIMA_INSTANCE}" --tty=false \
    --set ".cpus = ${LIMA_CPUS} | .memory = \"${LIMA_MEMORY}\" | .disk = \"${LIMA_DISK}\"" \
    "${TEMPLATE}"
fi

if [[ "$(limactl list "${LIMA_INSTANCE}" --format '{{.Status}}')" != "Running" ]]; then
  limactl start --tty=false "${LIMA_INSTANCE}"
fi

if [[ -f "${CRC_PULL_SECRET_HOST_FILE}" ]]; then
  limactl shell "${LIMA_INSTANCE}" sh -c 'mkdir -p "$HOME/.crc" && chmod 700 "$HOME/.crc"'
  limactl copy "${CRC_PULL_SECRET_HOST_FILE}" "${LIMA_INSTANCE}:.crc/pull-secret.json"
  limactl shell "${LIMA_INSTANCE}" sh -c 'chmod 600 "$HOME/.crc/pull-secret.json"'
else
  echo "Pull secret not found at ${CRC_PULL_SECRET_HOST_FILE}; not copied into the guest." >&2
fi

echo "Guest '${LIMA_INSTANCE}' is running. Next, inside the guest:"
echo "  limactl shell ${LIMA_INSTANCE} ${REPO_DIR}/scripts/check-prereqs.sh"
