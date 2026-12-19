# Development guide

## Prerequisites

- Docker with Buildx and QEMU/binfmt emulation for ARM (Docker Desktop includes it). `linux/arm/v5` may not be listed by `docker buildx inspect`, but `--platform linux/arm/v5` works through the ARM emulator.
- Docker Compose v2+ (tested with v5).
- `bash`, `curl`, `jq` (tests also use `sed`, `stat`). Scripts are compatible with macOS bash 3.2.
- Network access to `github.com` and `static.adtidy.org` during builds.

## Building

Run the scripts, don't source them (`./scripts/build.sh`, not `. ./scripts/build.sh`): sourcing would apply `set -euo pipefail` to your interactive shell, so the scripts refuse it.

```bash
scripts/build.sh                          # latest AdGuard Home -> adguardhome-armv5:<version> + :latest
scripts/build.sh --version v0.107.80      # pin a release
scripts/build.sh --tag my/agh:test        # custom tag(s), repeatable
scripts/build.sh --print-version          # just resolve and print the version
scripts/build.sh --no-dist                # skip the ./dist export
IMAGE=my/adguardhome-armv5 scripts/build.sh
```

Every local build (not `--push`) also exports the image to `./dist/` (gitignored) as a `docker save` tarball, ready to upload to a router before anything is published:

```
dist/<basename of IMAGE>-<version>.tar          # e.g. dist/adguardhome-armv5-v1.0.2.tar (~40 MB), contains all built tags
dist/<basename of IMAGE>-<version>.tar.sha256   # sha256sum format; check with: (cd dist && shasum -a 256 -c *.sha256)
```

Set `DIST_DIR=/path` to export elsewhere. A rebuild of the same version overwrites the file. Load it back locally with `docker load -i dist/adguardhome-armv5-v1.0.2.tar`.

Plain Docker works too (the Dockerfile resolves `latest` itself):

```bash
docker buildx build --pull --platform linux/arm/v5 --load -t adguardhome-armv5:dev .
docker buildx build --pull --platform linux/arm/v5 --build-arg ADGUARDHOME_VERSION=v1.0.2 --load -t adguardhome-armv5:v1.0.2 .
```

Every build downloads `version.json`; when a new AdGuard Home release appears, the download/verify layers are rebuilt automatically.

Always pass `--pull` (the scripts and `compose.yaml` do). See [Troubleshooting](#troubleshooting).

## Running locally

```bash
docker compose up --build            # wizard at http://localhost:3000, DNS on host port 5353
AGH_LOG_LEVEL=debug docker compose up --build
docker compose down
```

Compose variables (all optional): `ADGUARDHOME_VERSION`, `AGH_LOG_LEVEL`, `AGH_WEB_PORT` (3000), `AGH_HTTP_PORT` (8080 → container 80), `AGH_DNS_PORT` (5353 → container 53 tcp/udp), `AGH_DATA_DIR` (`./data`, gitignored; contains `work/` and `conf/`). After the setup wizard, keep the web UI on container port 3000 (or 80) so the published port still matches.

Direct `docker run`:

```bash
docker run -d --name agh --platform linux/arm/v5 \
  -p 3000:3000 -p 5353:53/udp \
  -v "$PWD/data/work:/opt/adguardhome/work" -v "$PWD/data/conf:/opt/adguardhome/conf" \
  -e AGH_LOG_LEVEL=info adguardhome-armv5:latest
docker run --rm --platform linux/arm/v5 adguardhome-armv5:latest --version
```

Under emulation AdGuard Home takes ~10–30 s to start.

On Docker Desktop for macOS, bind-mount sources must be in shared folders (e.g. the project dir); the macOS temp dir (`/var/folders`) is not shared by default.

## Tests

```bash
tests/run.sh                          # full suite (several minutes; builds images, runs containers under QEMU)
tests/run.sh test_entrypoint.sh       # single file
```

| File | Covers |
|---|---|
| `test_entrypoint.sh` | env → flag mapping, log level validation, dir creation/permissions (host only, fast) |
| `test_scripts.sh` | `build.sh`/`publish.sh` with a stub `docker`: refuse to be sourced (bash, zsh) without leaking shell options, normal execution, `./dist` export naming/options (host only, fast) |
| `test_build.sh` | `scripts/build.sh` default/latest/pinned/invalid versions, platform, image size, `./dist` tarball round trip (checksum, `docker load`, run), plain `docker build`. Builds `adguardhome-armv5:test` used by later tests |
| `test_runtime.sh` | install wizard API, setup via `/control/install/configure`, authenticated `/control/status`, DNS resolution |
| `test_env.sh` | custom work/conf dirs, `info`/`debug`/invalid log levels in a real container |
| `test_compose.sh` | `compose.yaml` builds and serves the wizard with data on bind mounts |
| `test_publish.sh` | `scripts/publish.sh` against a throwaway local `registry:2` (tags, `--no-latest`, platform) |

Tests write proof artefacts (logs, API responses) to `docs/proof/`. Runtime tests (`test_runtime.sh`, `test_env.sh`) expect `adguardhome-armv5:test` to exist — run `test_build.sh` first (or the full suite). Override with `TEST_IMAGE=...`.

## Publishing

```bash
docker login                                         # or docker login ghcr.io, etc.
IMAGE=docker.io/<user>/adguardhome-armv5 scripts/publish.sh               # latest release -> :<version> + :latest
IMAGE=docker.io/<user>/adguardhome-armv5 scripts/publish.sh --version v1.0.2 --no-latest
```

The pushed image is a single-platform `linux/arm/v5` image.

## Deploying to MikroTik RouterOS

RouterOS containers (the `container` package) can pull from a registry or import an image tarball. For manual deployment, build locally and take the tarball from `./dist/`:

```bash
./scripts/build.sh                         # -> dist/adguardhome-armv5-<version>.tar
```

Then upload the tar to the router, define mounts for `/opt/adguardhome/work` and `/opt/adguardhome/conf`, optional envs (`AGH_LOG_LEVEL`, `TZ`), and add the container. Refer to MikroTik's current container documentation (https://help.mikrotik.com/docs/display/ROS/Container) for the exact RouterOS commands for your version. Make sure the router's storage (ideally external disk) has room for the ~40 MB image plus AdGuard Home data.

## Troubleshooting

### `InvalidBaseImagePlatform: Base image debian:trixie-slim was pulled with platform "linux/arm/v5", expected "linux/arm64"`

Docker's classic image store (`overlay2`) keeps **one platform per tag**. If `debian:trixie-slim` was ever pulled or run for another platform (e.g. `docker run --platform linux/arm/v5 debian:trixie-slim`), the local tag points at that foreign-arch image. The Dockerfile's `fetch` stage runs on the build host's platform (`--platform=$BUILDPLATFORM`), so a build without `--pull` reuses the foreign image and runs that stage under emulation. The resulting image is still correct (the stage only produces architecture-neutral files), just slower to build.

- `scripts/build.sh` and `compose.yaml` always build with `--pull` / `pull: true`, so the correct native base image is used.
- BuildKit's lint check looks at the local tag's metadata, so the warning can still be printed while the foreign-arch tag exists locally. Clear it with:

  ```bash
  docker pull debian:trixie-slim        # re-tag the native platform locally
  ```

- Permanent fix: enable Docker Desktop's containerd image store (Settings → General → *Use containerd for pulling and storing images*), which stores multiple platforms per tag.
