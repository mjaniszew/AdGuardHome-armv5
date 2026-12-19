#!/bin/sh
# Maps environment variables to AdGuard Home CLI flags, then execs AdGuard Home.
# Extra container arguments are appended to the AdGuard Home command line.
set -eu

AGH_BIN="${AGH_BIN:-/opt/adguardhome/AdGuardHome}"
AGH_WORK_DIR="${AGH_WORK_DIR:-/opt/adguardhome/work}"
AGH_CONF_DIR="${AGH_CONF_DIR:-/opt/adguardhome/conf}"
AGH_LOG_LEVEL="${AGH_LOG_LEVEL:-info}"
AGH_NO_CHECK_UPDATE="${AGH_NO_CHECK_UPDATE:-true}"

# AdGuard Home only knows two log levels: info (default) and debug (-v/--verbose).
level="$(printf '%s' "$AGH_LOG_LEVEL" | tr '[:upper:]' '[:lower:]')"
case "$level" in
  info) verbose="" ;;
  debug) verbose="-v" ;;
  *) echo "entrypoint: invalid AGH_LOG_LEVEL '$AGH_LOG_LEVEL' (allowed: info, debug)" >&2; exit 1 ;;
esac

# Missing dirs are created private (0700), as AdGuard Home's permission check expects.
# Existing (e.g. bind-mounted) dirs are left untouched.
(umask 077 && mkdir -p "$AGH_WORK_DIR" "$AGH_CONF_DIR")

# Rebuild positional params: fixed flags first, then user-supplied args.
set -- -c "$AGH_CONF_DIR/AdGuardHome.yaml" -w "$AGH_WORK_DIR" ${verbose:+"$verbose"} "$@"
if [ "$AGH_NO_CHECK_UPDATE" = "true" ]; then set -- --no-check-update "$@"; fi

if [ "${AGH_DRY_RUN:-0}" = "1" ]; then echo "$AGH_BIN $*"; exit 0; fi
exec "$AGH_BIN" "$@"
