# Project overview

This project builds a AdGuard Home container variant for ARM 32bit v5 architecture for older ARM devices like Mikrotik Routers.

The official `adguard/adguardhome` image is published for `linux/386`, `amd64`, `arm/v6`, `arm/v7`, `arm64` and `ppc64le` only — there is no `linux/arm/v5` image. AdGuard Home itself does ship an official prebuilt `linux_armv5` binary, so this project packages that binary into a minimal ARMv5 container image.

## How the image is built

`Dockerfile` is a two-stage build:

1. **fetch** (`debian:trixie-slim`, runs natively on the build host via `--platform=$BUILDPLATFORM`)
   - resolves `ADGUARDHOME_VERSION` (`latest` → current release from `https://static.adtidy.org/adguardhome/release/version.json`),
   - downloads `AdGuardHome_linux_armv5.tar.gz` from the GitHub release,
   - verifies it against the release's `checksums.txt` (sha256), extracts it,
   - provides CA certificates and timezone data.
2. **runtime** (`busybox:1.37-glibc` for `linux/arm/v5`; Alpine has no ARMv5 build)
   - contains only busybox, CA certs, zoneinfo, the static AdGuard Home binary (`/opt/adguardhome/AdGuardHome`), the resolved version in `/opt/adguardhome/VERSION`, and `docker/entrypoint.sh`.
   - No `RUN` steps execute under emulation, so builds are fast. Image size is ~40 MB.

The entrypoint maps environment variables to AdGuard Home CLI flags, creates missing work/config directories (mode `0700`, as AdGuard Home's permission check expects) and `exec`s AdGuard Home. Any container arguments are appended to the AdGuard Home command line (e.g. `--version`, `--web-addr 0.0.0.0:8080`). The container runs as root, like the official image, so it can bind DNS (53) and DHCP (67) ports.

## Configuration

| Name | Kind | Default | Effect |
|---|---|---|---|
| `ADGUARDHOME_VERSION` | build arg | `latest` | AdGuard Home release tag to install (e.g. `v1.0.2`, `v0.107.80`) or `latest`. `scripts/build.sh` resolves `latest` to a concrete tag before building, so image tags, the `ADGUARDHOME_VERSION` env and the OCI version label carry the real version. |
| `AGH_WORK_DIR` | runtime env | `/opt/adguardhome/work` | AdGuard Home work dir (`-w`): filters, query log, stats |
| `AGH_CONF_DIR` | runtime env | `/opt/adguardhome/conf` | Directory holding `AdGuardHome.yaml` (`-c`) |
| `AGH_LOG_LEVEL` | runtime env | `info` | `info` or `debug` (adds `-v`). AdGuard Home has no other levels; any other value makes the container exit with an error. Case-insensitive. |
| `AGH_NO_CHECK_UPDATE` | runtime env | `true` | `true` passes `--no-check-update` (self-update is meaningless in a container) |
| `TZ` | runtime env | `UTC` | Container timezone (zoneinfo is included) |

Persist `AGH_WORK_DIR` and `AGH_CONF_DIR` as volumes/mounts. On first start AdGuard Home serves its setup wizard on port 3000.

Exposed ports (same as upstream): 53 tcp/udp (DNS), 67/udp + 68/udp (DHCP), 80/tcp, 443 tcp/udp, 3000 tcp/udp (web UI / DoH), 853 tcp/udp (DoT/DoQ), 5443 tcp/udp (DNSCrypt), 6060/tcp (pprof).

## Repository layout

| Path | Purpose |
|---|---|
| `Dockerfile` | multi-stage ARMv5 image build |
| `docker/entrypoint.sh` | env → AdGuard Home flags, directory setup |
| `scripts/build.sh` | build the image for `linux/arm/v5` (load locally + export tarball to `dist/`, or push) |
| `scripts/publish.sh` | build and push `<version>` and `latest` tags to a registry |
| `compose.yaml` | local development stack (runs the ARMv5 image under QEMU) |
| `dist/` | build output: `docker save` tarballs + `.sha256` for manual router deployment (gitignored) |
| `tests/` | bash test suite (`tests/run.sh`) exercising the real image |
| `docs/DEVELOPMENT.md` | detailed development, testing, publishing and deployment guide |
| `docs/tasks/`, `docs/plans/`, `docs/proof/` | task definitions, implementation plans, proof-of-work artefacts (gitignored) |

## Development workflow

1. Tasks are described in `docs/tasks/`. For each task an implementation plan is written to `docs/plans/` and reviewed before implementation.
2. Development is test-driven: add/extend a failing test in `tests/`, then implement until `tests/run.sh` passes.
3. Build locally with `scripts/build.sh` (also exports `dist/<name>-<version>.tar` for manual deployment to a router), run interactively with `docker compose up --build` (emulated ARMv5 on x86/ARM64 hosts).
4. Proof of work (API responses, logs, screenshots) is written to `docs/proof/`.
5. Commit often; publishing (`scripts/publish.sh`) and pushing to remotes are done by the maintainer.

See `docs/DEVELOPMENT.md` for commands and details.
