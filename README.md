# openshift-local

Scripts and documentation for running [OpenShift Local (CRC)](https://crc.dev/) inside a Lima guest on a Bluefin host.

## Layout

- [docs/install.md](docs/install.md): full setup guide.
- [docs/plan.md](docs/plan.md): installation plan and status.
- [lima/openshift-local.yaml](lima/openshift-local.yaml): Lima guest template with nested virtualization enabled.
- [config/crc.env](config/crc.env): Lima and CRC sizing, preset, and paths.
- [justfile](justfile): task runner wrapping the steps below. Run `just` to list recipes.
- `scripts/lima-up.sh`: host script. Creates and starts the guest, and copies the pull secret in.
- `scripts/check-prereqs.sh`: read-only preflight, run inside the guest.
- `scripts/install-crc.sh`: downloads and verifies the `crc` binary into `~/bin`, run inside the guest.
- `scripts/configure-crc.sh`: applies `config/crc.env` with `crc config set`, run inside the guest.

## Quick start

On the host:

```bash
scripts/lima-up.sh
```

Inside the guest (`limactl shell openshift-local`), with the repo at its host path:

```bash
scripts/check-prereqs.sh
scripts/install-crc.sh
scripts/configure-crc.sh
crc setup && crc start
```

With [just](https://just.systems/) installed, the same steps are available as recipes. On the host, `just up` creates the guest. Inside the guest, run `just check-prereqs`, `just install-crc`, `just configure-crc`, `just crc-setup`, and `just crc-start`. From the host, `just guest <recipe>` runs a guest recipe through `limactl shell`. This needs `just` installed in the guest.

The pull secret is kept in `.crc/pull-secret.json` inside this repo and is git-ignored. See [docs/install.md](docs/install.md#2-pull-secret).
