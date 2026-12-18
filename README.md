# openshift-local

Scripts and documentation for running [OpenShift Local (CRC)](https://crc.dev/) inside a Lima guest on a Bluefin host.

## Layout

- [docs/install.md](docs/install.md): full setup guide.
- [docs/plan.md](docs/plan.md): installation plan and status.
- [lima/openshift-local.yaml](lima/openshift-local.yaml): Lima guest template with nested virtualization enabled.
- [config/crc.env](config/crc.env): Lima and CRC sizing, preset, and paths.
- [justfile](justfile): recipes for the host and guest setup steps. Run `just` to list them.

## Quick start

On the host:

```bash
just up
```

`just up` creates and starts the guest, copies in the pull secret, checks prerequisites, and runs `just crc-run` inside the guest. `just crc-run` installs CRC if it is missing, applies the configuration, runs `crc setup` if it has not run yet, and starts the cluster if it is not running. It skips any step that is already done. The individual recipes (`install-crc`, `configure-crc`, `crc-setup`, `crc-start`) are still available inside the guest.

To stop the cluster and the guest, run `just down` on the host. It does not delete anything, so `just up` brings the cluster back.

Install [just](https://just.systems/) on the host and in the guest. From the host, `just guest <recipe>` runs a guest recipe through `limactl shell`.

The pull secret is kept in `.crc/pull-secret.json` inside this repo and is git-ignored. See [docs/install.md](docs/install.md#2-pull-secret).
