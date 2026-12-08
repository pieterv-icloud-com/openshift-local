# Installing OpenShift Local (CRC)

This guide covers a Bluefin (or other Fedora-based) host. The target is a machine with 64 GB RAM. The values in [config/crc.env](../config/crc.env) are sized for it.

## 1. Host prerequisites

- CPU virtualization enabled in firmware (`vmx` or `svm`).
- `libvirt` and `NetworkManager` installed and running. Bluefin is immutable, so add missing packages with `rpm-ostree` and reboot:

  ```bash
  sudo rpm-ostree install libvirt NetworkManager
  systemctl reboot
  ```

- Enable the services:

  ```bash
  sudo systemctl enable --now libvirtd NetworkManager
  ```

- Add your user to the `libvirt` group, then log out and back in:

  ```bash
  sudo usermod -aG libvirt "$USER"
  ```

CRC does not support nested virtualization.

## 2. Pull secret

Download the pull secret from <https://console.redhat.com/openshift/create/local> and save it outside the repo:

```bash
mkdir -p ~/.crc
mv ~/Downloads/pull-secret.txt ~/.crc/pull-secret.json   # adjust the source name
chmod 600 ~/.crc/pull-secret.json
```

Never commit the pull secret. `.gitignore` excludes common secret filenames, but keep the file outside the repo anyway.

## 3. Check the host

```bash
scripts/check-prereqs.sh
```

Every required check must print `PASS`. The script exits non-zero on any `FAIL`.

## 4. Install the CRC binary

```bash
scripts/install-crc.sh
export PATH="$HOME/bin:$PATH"   # add to ~/.bashrc to make it permanent
crc version
```

The script downloads the latest release from the OpenShift mirror and verifies its SHA-256 checksum. Re-run with `--force` to reinstall.

## 5. Apply configuration

Settings live in [config/crc.env](../config/crc.env). Change them there, then run:

```bash
scripts/configure-crc.sh
```

This runs `crc config set` for the preset, CPUs, memory, disk size, and pull secret. Run it before `crc setup`. Changing the preset after setup requires `crc delete` and `crc setup` again.

## 6. Set up and start the cluster

```bash
crc setup
crc start
eval "$(crc oc-env)"
oc whoami
```

`crc start` prints the `kubeadmin` password and the console URL. Retrieve them later with:

```bash
crc console --credentials
```

## 7. Verify

```bash
crc status              # cluster should be Running
oc get nodes            # one node in Ready state
crc console --url       # console should be reachable in a browser
```

Confirm the cluster survives a restart:

```bash
crc stop && crc start
```

## Troubleshooting

- **`/dev/kvm` not writable:** Check that the `kvm` module is loaded and your user is in the `kvm` or `libvirt` group. Log out and back in after group changes.
- **`crc setup` fails on libvirt:** Confirm `libvirtd` is active and your user is in the `libvirt` group.
- **Preflight memory failure:** The host must have at least `CRC_MEMORY_MIB` available. Stop other workloads or lower the memory setting.
- **Pull secret not applied:** Confirm the file exists at the path in `config/crc.env`, then re-run `scripts/configure-crc.sh`.
