set shell := ["bash", "-euo", "pipefail", "-c"]

export PATH := env('HOME') + '/bin:' + env('PATH')

instance := "openshift-local"

# Host: list recipes
default:
    @just --list

# Host: create and start the Lima guest, then copy the pull secret into it
up:
    #!/usr/bin/env bash
    set -euo pipefail
    source config/crc.env

    # Validate before touching the VM, so an invalid secret never leaves the instance half-started.
    if [[ -f "${CRC_PULL_SECRET_HOST_FILE}" ]] && ! python3 -c 'import json, sys; json.load(open(sys.argv[1]))' "${CRC_PULL_SECRET_HOST_FILE}" 2>/dev/null; then
      echo "Pull secret at ${CRC_PULL_SECRET_HOST_FILE} is not valid JSON; fix it and re-run just up." >&2
      exit 1
    fi

    TEMPLATE="lima/openshift-local.yaml"
    EXISTING="$(limactl list -q)"

    if ! grep -qx "${LIMA_INSTANCE}" <<<"${EXISTING}"; then
      limactl create --name "${LIMA_INSTANCE}" --tty=false \
        --set ".cpus = ${LIMA_CPUS} | .memory = \"${LIMA_MEMORY}\" | .disk = \"${LIMA_DISK}\"" \
        "${TEMPLATE}"
    fi

    if [[ "$(limactl list "${LIMA_INSTANCE}" --format '{{ "{{" }}.Status{{ "}}" }}')" != "Running" ]]; then
      limactl start --tty=false "${LIMA_INSTANCE}"
    fi

    if [[ -f "${CRC_PULL_SECRET_HOST_FILE}" ]]; then
      limactl shell "${LIMA_INSTANCE}" sh -c 'mkdir -p "$HOME/.crc" && chmod 700 "$HOME/.crc"'
      limactl copy "${CRC_PULL_SECRET_HOST_FILE}" "${LIMA_INSTANCE}:.crc/pull-secret.json"
      limactl shell "${LIMA_INSTANCE}" sh -c 'chmod 600 "$HOME/.crc/pull-secret.json"'
    else
      echo "Pull secret not found at ${CRC_PULL_SECRET_HOST_FILE}; not copied into the guest." >&2
    fi

    # Guests created before `just` was added to the template need it installed here.
    limactl shell "${LIMA_INSTANCE}" sh -c 'command -v just >/dev/null || sudo dnf install -y just'

    # CRC's libvirt/qemu process must traverse ~/.crc to access its qcow2 disk.
    limactl shell "${LIMA_INSTANCE}" sh -c 'chmod 711 "$HOME/.crc" "$HOME/.crc/machines" "$HOME/.crc/machines/crc" 2>/dev/null || true'

    echo "Guest '${LIMA_INSTANCE}' is running; checking prerequisites and bringing up CRC."
    limactl shell "${LIMA_INSTANCE}" just --justfile "{{justfile()}}" --working-directory "{{justfile_directory()}}" check-prereqs
    limactl shell "${LIMA_INSTANCE}" just --justfile "{{justfile()}}" --working-directory "{{justfile_directory()}}" crc-run

# Host: stop the CRC cluster, then stop the Lima guest. Does not delete anything.
down:
    #!/usr/bin/env bash
    set -euo pipefail
    source config/crc.env

    if [[ "$(limactl list "${LIMA_INSTANCE}" --format '{{ "{{" }}.Status{{ "}}" }}' 2>/dev/null)" != "Running" ]]; then
      echo "Guest '${LIMA_INSTANCE}' is not running; nothing to stop."
      exit 0
    fi

    limactl shell "${LIMA_INSTANCE}" sh -c 'if crc status -o json 2>/dev/null | grep -qE "\"crcStatus\": *\"Running\""; then crc stop; else echo "Cluster not running."; fi'
    limactl stop "${LIMA_INSTANCE}"
    echo "Guest '${LIMA_INSTANCE}' stopped."

# Host: open a shell in the guest
shell:
    limactl shell {{instance}}

# Host: run a recipe inside the guest, e.g. `just guest install-crc force=yes`
guest recipe *args:
    limactl shell {{instance}} just --justfile '{{justfile()}}' --working-directory '{{justfile_directory()}}' {{recipe}} {{args}}

# Guest: read-only preflight. Exits non-zero if any required check fails.
check-prereqs:
    #!/usr/bin/env bash
    set -uo pipefail
    source config/crc.env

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
    # A running CRC VM already holds its RAM, so the free-memory check only applies before it starts.
    CRC="$(command -v crc || echo "${CRC_BIN_DIR}/crc")"
    CRC_STATUS_JSON="$("${CRC}" status -o json 2>/dev/null || true)"
    if grep -qE '"crcStatus": *"Running"' <<<"${CRC_STATUS_JSON}"; then
      pass "CRC VM already running; memory already allocated (available ${MEM_AVAILABLE_MIB} MiB)"
    elif (( MEM_AVAILABLE_MIB >= CRC_MEMORY_MIB )); then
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

    if [[ ! -f "${CRC_PULL_SECRET_FILE}" ]]; then
      fail "Pull secret not found at ${CRC_PULL_SECRET_FILE}"
    elif ! python3 -c 'import json, sys; json.load(open(sys.argv[1]))' "${CRC_PULL_SECRET_FILE}" 2>/dev/null; then
      fail "Pull secret at ${CRC_PULL_SECRET_FILE} is not valid JSON"
    else
      pass "Pull secret present and valid JSON at ${CRC_PULL_SECRET_FILE}"
    fi

    if [[ -x "${CRC_BIN_DIR}/crc" ]] || command -v crc >/dev/null 2>&1; then
      pass "crc binary found"
    else
      warn "crc binary not found; run just install-crc"
    fi

    exit "${FAILED}"

# Guest: install the crc binary into ~/bin. Pass force=yes to reinstall.
install-crc force="":
    #!/usr/bin/env bash
    set -euo pipefail
    source config/crc.env

    ARCHIVE="crc-linux-amd64.tar.xz"
    TARGET="${CRC_BIN_DIR}/crc"

    if [[ -x "${TARGET}" && "{{force}}" != "force=yes" ]]; then
      echo "crc already installed at ${TARGET}: $("${TARGET}" version | head -n1)"
      echo "Re-run with: just install-crc force=yes"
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

# Guest: apply config/crc.env with `crc config set`. Run after install-crc, before crc-setup.
configure-crc:
    #!/usr/bin/env bash
    set -euo pipefail
    source config/crc.env

    CRC="$(command -v crc || true)"
    CRC="${CRC:-${CRC_BIN_DIR}/crc}"
    if [[ ! -x "${CRC}" ]]; then
      echo "crc not found; run just install-crc first" >&2
      exit 1
    fi

    "${CRC}" config set preset "${CRC_PRESET}"
    "${CRC}" config set cpus "${CRC_CPUS}"
    "${CRC}" config set memory "${CRC_MEMORY_MIB}"
    "${CRC}" config set disk-size "${CRC_DISK_GIB}"

    if [[ -f "${CRC_PULL_SECRET_FILE}" ]]; then
      if ! python3 -c 'import json, sys; json.load(open(sys.argv[1]))' "${CRC_PULL_SECRET_FILE}" 2>/dev/null; then
        echo "Pull secret at ${CRC_PULL_SECRET_FILE} is not valid JSON; not configuring crc with it." >&2
        exit 1
      fi
      "${CRC}" config set pull-secret-file "${CRC_PULL_SECRET_FILE}"
    else
      echo "Pull secret not found at ${CRC_PULL_SECRET_FILE}; skipping pull-secret-file." >&2
      echo "Download it from https://console.redhat.com/openshift/create/local and save it there." >&2
    fi

    "${CRC}" config view

# Guest: bring the cluster up. Runs only the steps that are still needed.
crc-run:
    #!/usr/bin/env bash
    set -euo pipefail
    source config/crc.env

    CRC="$(command -v crc || true)"
    CRC="${CRC:-${CRC_BIN_DIR}/crc}"
    if [[ ! -x "${CRC}" ]]; then
      echo "crc not installed; running install-crc"
      {{just_executable()}} install-crc
      CRC="${CRC_BIN_DIR}/crc"
    fi

    # Config is idempotent, so apply it on every run to keep crc in sync with config/crc.env.
    {{just_executable()}} configure-crc

    # `crc setup` caches the bundle in ~/.crc/cache. An interrupted setup can leave the bundle behind,
    # so also require the marker that crc-setup writes only after a successful run.
    if [[ -f "${HOME}/.crc/setup-complete" ]] && compgen -G "${HOME}/.crc/cache/*.crcbundle" >/dev/null; then
      echo "crc setup already done (bundle cached)"
    else
      echo "crc setup not done; running crc-setup"
      {{just_executable()}} crc-setup
    fi

    CRC_STATUS_JSON="$("${CRC}" status -o json 2>/dev/null || true)"
    if grep -qE '"openshiftStatus": *"Running"' <<<"${CRC_STATUS_JSON}"; then
      echo "Cluster already running"
    else
      echo "Cluster not running; running crc-start"
      {{just_executable()}} crc-start
    fi

# Guest: run `crc setup` (installs the bundle, takes a while). Aborts after 30m and writes a marker on success.
crc-setup:
    timeout 30m crc setup
    touch "${HOME}/.crc/setup-complete"

# Guest: run `crc start` (about 20 minutes on first start). Retries because the REST API token step can
# time out while kube-apiserver is still coming up; re-running `crc start` resumes the existing VM.
crc-start:
    #!/usr/bin/env bash
    set -euo pipefail
    for attempt in 1 2 3; do
      if crc start; then
        exit 0
      fi
      echo "crc start attempt ${attempt}/3 failed" >&2
      sleep 60
    done
    echo "crc start failed after 3 attempts" >&2
    exit 1

# Guest: show cluster status
crc-status:
    crc status

# Guest: stop the cluster
crc-stop:
    crc stop
