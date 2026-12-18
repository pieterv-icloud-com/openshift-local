# Installing OpenShift Local (CRC)

This guide runs CRC inside a Lima guest on a Bluefin host. The guest is named `openshift-local`. The target is a machine with 64 GB RAM, and the values in [config/crc.env](../config/crc.env) are sized for it.

CRC does not officially support nested virtualization. This setup depends on it, so verify the cluster comes up before relying on it.

The steps use the [justfile](../justfile). Run `just` to list the recipes. Host recipes (`just up`, `just shell`) run on the host. The others run inside the guest, or from the host with `just guest <recipe>`. Both need `just` installed in the guest.

## 1. Host prerequisites

- CPU virtualization enabled in firmware (`vmx` or `svm`).
- Nested KVM enabled. This should print `Y`:

  ```bash
  cat /sys/module/kvm_intel/parameters/nested   # or kvm_amd
  ```

- Lima installed, with `limactl` on your `PATH`.
- Your user can run `limactl` without sudo.

Everything else (libvirt, NetworkManager, podman) is installed inside the guest.

## 2. Pull secret

Download the pull secret from <https://console.redhat.com/openshift/create/local> and save it in the repo:

```bash
mkdir -p .crc
mv ~/Downloads/pull-secret.txt .crc/pull-secret.json   # adjust the source name
chmod 600 .crc/pull-secret.json
```

`just up` copies it into the guest. The path `.crc/` is git-ignored, so the file is never committed. Do not move it into a tracked path or add it to git.

## 3. Create the guest

Run on the host:

```bash
just up
```

This creates the `openshift-local` instance from [lima/openshift-local.yaml](../lima/openshift-local.yaml), sized from `config/crc.env`. It starts the guest, installs libvirt, NetworkManager, and podman, and copies the pull secret in. The recipe is idempotent.

`just up` also runs `just crc-run` in the guest, so CRC is installed, set up, and started by the same command. To stop the cluster and the guest, run `just down` on the host. Nothing is deleted.

Open a shell in the guest with `limactl shell openshift-local`. The repo is mounted read-only at its host path, so the recipes run inside the guest as-is.

## 4. Check the guest

```bash
just guest check-prereqs
```

Every required check must print `PASS`. The recipe exits non-zero on any `FAIL`. Inside the guest, the CPU check counts vCPUs.

## 5. Install the CRC binary

```bash
just guest install-crc
```

The script downloads the latest release from the OpenShift mirror and verifies its SHA-256 checksum. It installs to `~/bin` in the guest. Re-run with `just guest install-crc force=yes` to reinstall.

## 6. Apply configuration

Settings live in [config/crc.env](../config/crc.env). Change them there, run `just up` again if you changed the `LIMA_*` values, then run:

```bash
just guest configure-crc
```

This runs `crc config set` for the preset, CPUs, memory, disk size, and pull secret. Run it before `crc setup`. Changing the preset after setup requires `crc delete` and `crc setup` again.

## 7. Set up and start the cluster

Inside the guest:

```bash
limactl shell openshift-local
export PATH="$HOME/bin:$PATH"   # add to ~/.bashrc in the guest to make it permanent
crc setup
crc start
eval "$(crc oc-env)"
oc whoami
```

Or, from inside the guest, let `just` run only the steps that are still needed (install, configure, setup, start):

```bash
just crc-run
```

`crc start` prints the `kubeadmin` password and the console URL. Retrieve them later with:

```bash
crc console --credentials
```

## 8. Verify

```bash
crc status              # cluster should be Running
oc get nodes            # one node in Ready state
crc console --url       # console should be reachable from the host browser
```

Confirm the cluster survives a restart of the guest:

```bash
crc stop && crc start
```

## Troubleshooting

- **`/dev/kvm` not writable in the guest:** Confirm `nestedVirtualization` is in the guest config and the host's nested KVM is enabled. Run `limactl shell openshift-local ls -l /dev/kvm`.
- **`crc setup` fails on libvirt:** Confirm `libvirtd` is active in the guest and your user is in the `libvirt` group. Log out and back in after group changes.
- **Preflight memory failure:** The guest must have more than `CRC_MEMORY_MIB` available. Raise `LIMA_MEMORY` and re-run `just up`, or lower the CRC memory setting.
- **Pull secret not applied:** Confirm the file exists at `~/.crc/pull-secret.json` in the guest, then re-run `just up` and `just guest configure-crc`.
- **CRC disk permission denied:** `just up` grants the libvirt `qemu` process traversal access to `~/.crc/machines/crc` and the paths above it. Re-run `just up`, then retry `crc start`.
- **CRC start reports a stale `docker.sock`:** Restart the CRC daemon and remove only the stale socket, then retry:

  ```bash
  rm -f ~/.crc/machines/crc/docker.sock
  systemctl --user restart crc-daemon.service
  crc start
  ```

- **Cluster unstable under nested virt:** This is the unsupported part of the setup. Consider running CRC directly on the host instead.
