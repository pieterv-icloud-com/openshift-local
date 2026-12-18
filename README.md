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

`just up` creates and starts the guest, copies in the pull secret, installs k9s, checks prerequisites, and runs `just crc-run` inside the guest. `just crc-run` installs CRC if it is missing, applies the configuration, runs `crc setup` if it has not run yet, and starts the cluster if it is not running. It skips any step that is already done. The individual recipes (`install-crc`, `configure-crc`, `crc-setup`, `crc-start`) are still available inside the guest.

To open the web console in a host browser, run `just console` on the host and leave it running (it asks for sudo for port 443). To browse the cluster in the terminal, run `just k9s`.

To stop the cluster and the guest, run `just down` on the host. It does not delete anything, so `just up` brings the cluster back.

Install [just](https://just.systems/) on the host and in the guest. From the host, `just guest <recipe>` runs a guest recipe through `limactl shell`.

The pull secret is kept in `.crc/pull-secret.json` inside this repo and is git-ignored. See [docs/install.md](docs/install.md#2-pull-secret).
