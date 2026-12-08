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
| Pull secret | `~/.crc/pull-secret.json` (outside repo) | User |
| Start cluster in this session | No | User |

## Constraints
- Upstream minimums for the OpenShift preset: 4 physical cores, 10.5 GB free memory, 35 GB storage. CRC does not support nested virtualization.
- Bluefin is immutable. Add missing packages with `rpm-ostree install` and a reboot, not `dnf`.
- `crc config set memory` is validated against the host's total RAM, so it can't be applied on a host with less than about 17 GB.
- The pull secret must never be committed.

## Phases

### Phase 1: Repo scaffolding (done)
- `config/crc.env`: shared settings sourced by the scripts.
- `scripts/check-prereqs.sh`: read-only preflight. Exits non-zero on any required failure.
- `scripts/install-crc.sh`: downloads the latest CRC from the OpenShift mirror, verifies SHA-256, installs to `~/bin`. Idempotent, `--force` reinstalls.
- `scripts/configure-crc.sh`: applies config with `crc config set`. Skips the pull secret with a message if missing.
- `docs/install.md`, `README.md`, `.gitignore`.

### Phase 2: Target host preparation (manual, on the 64 GB machine)
1. Confirm CPU virtualization (`vmx`/`svm`) is enabled in firmware.
2. Install and enable `libvirt` and `NetworkManager` with `rpm-ostree` if missing. Reboot.
3. Enable services: `systemctl enable --now libvirtd NetworkManager`.
4. Add the user to the `libvirt` group. Log out and back in.
5. Save the pull secret to `~/.crc/pull-secret.json` with mode 600.

### Phase 3: Install and configure
1. `scripts/check-prereqs.sh`. All required checks must PASS.
2. `scripts/install-crc.sh`, then add `~/bin` to `PATH`.
3. `scripts/configure-crc.sh`.

### Phase 4: Setup and start
1. `crc setup`
2. `crc start`
3. `eval "$(crc oc-env)"`

### Phase 5: Verification
- `crc status` reports Running.
- `oc get nodes` shows one node in Ready.
- `crc console --url` responds in a browser.
- `crc stop && crc start` brings the cluster back.

## Status on the current host
- Phase 1 complete and tested: shellcheck clean, installer verified end-to-end (crc 2.65.0 installed to `~/bin`), preflight reports the expected gaps.
- Blockers here, expected and not to be fixed on this host: 16 GB total RAM (cluster can't run), `libvirtd` inactive, pull secret not downloaded.
- `configure-crc.sh` partially applied on this host (preset and CPUs set; memory rejected). Re-run on the target.

## Risks
- Memory: if the target host runs other large workloads, `check-prereqs.sh` will fail on the memory check. Lower `CRC_MEMORY_MIB` or free memory.
- Preset change after `crc setup` requires `crc delete` and `crc setup` again.
- CRC versions move. `install-crc.sh` pulls `latest`, so pin a version if reproducibility matters.
