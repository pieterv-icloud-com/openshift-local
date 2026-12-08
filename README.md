# openshift-local

Scripts and documentation for installing and running [OpenShift Local (CRC)](https://crc.dev/) on a Bluefin host.

## Layout

- [docs/install.md](docs/install.md): full setup guide.
- [config/crc.env](config/crc.env): sizing, preset, and paths used by the scripts.
- `scripts/check-prereqs.sh`: read-only host preflight.
- `scripts/install-crc.sh`: downloads and verifies the `crc` binary into `~/bin`.
- `scripts/configure-crc.sh`: applies `config/crc.env` with `crc config set`.

## Quick start

```bash
scripts/check-prereqs.sh
scripts/install-crc.sh
scripts/configure-crc.sh
crc setup && crc start
```

The pull secret is not stored in this repo. See [docs/install.md](docs/install.md#2-pull-secret).
