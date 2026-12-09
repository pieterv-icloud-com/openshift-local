# Plan: Installing OpenShift Local (CRC)

## Goal
Set up OpenShift Local (CRC, OpenShift Container Platform preset) on a Bluefin host with 64 GB RAM. This repo holds the scripts and docs. The cluster is started on the target machine, not on the current host.

## Decisions
| Setting | Value | Source |
|---|---|---|
| Preset | `openshift` | User |
| vCPUs | 6 | Default, user said target has enough resources |
| Memory | 16384 MiB | Default, user said target has enough resources |
| Disk | 50 GiB | Default, user said target has enough resources |
| Pull secret | `.crc/pull-secret.json` (in repo, git-ignored) | User |
| Start cluster in this session | No | User |

## Constraints
- Upstream minimums for the OpenShift preset: 4 physical cores, 10.5 GB free memory, 35 GB storage. CRC does not support nested virtualization.
- Bluefin is immutable. Add missing packages with `rpm-ostree install` and a reboot, not `dnf`.
- `crc config set memory` is validated against the RAM visible to the environment it runs in. Inside the guest, that's the Lima VM's memory, so the guest must have more than `CRC_MEMORY_MIB`.
- CRC does not officially support nested virtualization. Running it in Lima is a supported-by-us workaround, not a supported CRC configuration. Verify the cluster comes up before relying on it.
- The pull secret must never be committed.

## Tooling
- Lima manages the VM. CRC runs inside a new Lima instance named `openshift-local`.
- Podman is installed inside the Lima instance.
- Lima guest: Fedora, x86_64, `vmType: qemu`, `nestedVirtualization: true`. Sizing comes from `config/crc.env` (`LIMA_CPUS`, `LIMA_MEMORY`, `LIMA_DISK`).
- Host runs `just up`. The guest runs the CRC recipes through `just guest <recipe>`.

## Phases

### Phase 1: Repo scaffolding (done)
- `config/crc.env`: shared settings sourced by the scripts.
- `just check-prereqs`: read-only preflight. Exits non-zero on any required failure.
- `just install-crc`: downloads the latest CRC from the OpenShift mirror, verifies SHA-256, installs to `~/bin`. Idempotent, `force=yes` reinstalls.
- `just configure-crc`: applies config with `crc config set`. Skips the pull secret with a message if missing.
- `docs/install.md`, `README.md`, `.gitignore`.

### Phase 2: Host preparation (done)
1. Confirm CPU virtualization (`vmx`/`svm`) is enabled in firmware.
2. Confirm nested KVM: `cat /sys/module/kvm_intel/parameters/nested` (or `kvm_amd`) prints `Y`.
3. Install Lima (`limactl` on PATH).
4. Save the pull secret to `.crc/pull-secret.json` in the repo with mode 600 on the host. `just up` copies it into the guest.

### Phase 3: Create the Lima guest (host) (done)
1. `just up` creates the `openshift-local` instance from `lima/openshift-local.yaml`, starts it, and copies the pull secret in.
2. The provision step installs `libvirt`, `NetworkManager`, `podman`, and `virtiofsd` in the guest, and adds the user to the `libvirt` and `kvm` groups. `virtiofsd` is required by `crc start`.

### Phase 4: Install and configure (inside the guest)
Run each recipe with `just guest <recipe>`. The repo is visible read-only at its host path.
1. `just guest check-prereqs`. All required checks must PASS.
2. `just guest install-crc`. The binary goes to `~/bin` in the guest.
3. `just guest configure-crc`.

### Phase 5: Setup and start (inside the guest)
1. `crc setup`
2. `crc start`
3. `eval "$(crc oc-env)"`

### Phase 6: Verification
- `crc status` reports Running.
- `oc get nodes` shows one node in Ready.
- `crc console --url` responds in a browser.
- `crc stop && crc start` brings the cluster back.

## Status on the current host
- Lima scaffolding added: `lima/openshift-local.yaml` and `scripts/lima-up.sh`. The template validates (`limactl validate`), and `limactl create` applies the `--set` sizing and `nestedVirtualization: true`. The test instance was deleted.
- Nested KVM is enabled on this host (`kvm_amd` nested=1, AMD SVM), and Lima 2.3.1 is installed.
- Pull secret is at `.crc/pull-secret.json` in the repo (git-ignored, mode 600).
- Phase 3 ran on this host. `scripts/lima-up.sh` created and started the `openshift-local` guest (8 vCPU, 20 GiB RAM, 100 GiB disk). Verified inside the guest: the pull secret is at `~/.crc/pull-secret.json` (mode 600), `libvirt`, `NetworkManager`, and `podman` are installed, `libvirtd` is active, `/dev/kvm` is present, and the user is in the `libvirt` and `kvm` groups. Group membership applies to new login sessions.
- Phase 5 ran in the guest. `crc setup` finished. The first `crc start` failed with `Unable to find a satisfying virtiofsd`, because the provision step did not install `virtiofsd`. I installed it by hand with `dnf` in the guest, and the template now installs it. After that, `crc start` brought the cluster up. `crc status` reports the VM and OpenShift as Running. `oc get nodes` shows `crc` Ready. All cluster operators are Available and not Degraded. CRC logged a warning that operators were not stable after 11 minutes, but the cluster reached Running.
- Phase 6 partly verified: `crc status`, `oc get nodes`, and `crc console --url` checked out. The browser check and the `crc stop && crc start` cycle have not run yet.
- On 2026-12-09, a guest restart left CRC stopped. Re-starting CRC after the reboot hit a stale `docker.sock`, then a libvirt permission denial on `~/.crc/machines/crc/crc.qcow2`. The stale socket and qemu traversal issue were diagnosed; `just up` now applies the required directory traversal permissions on each run. A subsequent `crc start` reached the CRC VM and OpenShift but reported three degraded operators (`authentication`, `console`, and `ingress`) and remained unsettled past ten minutes, so browser and stop/start-cycle verification are still incomplete.
- Phase 4 ran in the guest. `check-prereqs.sh` passes all required checks. `install-crc.sh` installed CRC 2.65.0 to `~/bin/crc` with a verified checksum. `configure-crc.sh` set the pull secret, 6 CPUs, 16384 MiB memory, and 50 GiB disk. The first preflight warned that the user was not in the `libvirt` group. Restarting the guest fixed it, since the old SSH session kept stale groups.
- Earlier installer and preflight results still stand: `install-crc.sh` was verified end-to-end (crc 2.65.0 to `~/bin`), and the preflight reports the expected gaps for this host.
- Existing Lima instance `podman` was left untouched.

## Risks
- CRC does not support nested virtualization. The cluster may fail to start or be unstable. The fallback is running CRC directly on the host.
- Memory: the guest needs more than `CRC_MEMORY_MIB`, and the host needs room for the guest. `LIMA_MEMORY` is 20 GiB against CRC's 16 GiB.
- Inside the guest, `just check-prereqs` counts vCPUs as physical cores. The check is weaker there than on bare metal.
- Preset change after `crc setup` requires `crc delete` and `crc setup` again.
- CRC versions move. `just install-crc` pulls `latest`, so pin a version if reproducibility matters.
