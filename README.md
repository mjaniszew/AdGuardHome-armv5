# AdGuardHome-armv5
AdGuard Home Docker image for ARM 32bit v5

The official AdGuard Home image has no `linux/arm/v5` variant. This project packages the official AdGuard Home `linux_armv5` release binary (checksum-verified) into a small (~40 MB) busybox-based image for older ARM devices such as MikroTik routers.

## Quick start

```bash
./scripts/build.sh                                # builds adguardhome-armv5:<latest version> and :latest,
                                                  # exports dist/adguardhome-armv5-<version>.tar for manual router upload
docker compose up --build                         # local run under emulation, wizard on http://localhost:3000
IMAGE=docker.io/<user>/adguardhome-armv5 scripts/publish.sh   # push to a registry (after docker login)
tests/run.sh                                      # test suite
```

## Configuration

| Variable | Kind | Default | Description |
|---|---|---|---|
| `ADGUARDHOME_VERSION` | build arg | `latest` | AdGuard Home release to install, e.g. `v1.0.2` |
| `AGH_WORK_DIR` | env | `/opt/adguardhome/work` | work directory (persist it) |
| `AGH_CONF_DIR` | env | `/opt/adguardhome/conf` | config directory with `AdGuardHome.yaml` (persist it) |
| `AGH_LOG_LEVEL` | env | `info` | `info` or `debug` |
| `AGH_NO_CHECK_UPDATE` | env | `true` | disable AdGuard Home's self-update check |
| `TZ` | env | `UTC` | timezone |

Extra container arguments are passed to AdGuard Home (e.g. `docker run ... adguardhome-armv5 --version`).

## Documentation

- [docs/OVERVIEW.md](docs/OVERVIEW.md) — how the image is built and the development workflow
- [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) — building, running, testing, publishing, MikroTik deployment

## License

The scripts in this repository are MIT licensed (see `LICENSE`). The resulting image contains AdGuard Home, which is licensed under GPL-3.0.
