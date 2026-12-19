# syntax=docker/dockerfile:1
# AdGuard Home for linux/arm/v5 (ARMv5, e.g. MikroTik routers).
# Build: scripts/build.sh [--version vX.Y.Z|latest]   (or: docker buildx build --platform linux/arm/v5 .)

ARG ADGUARDHOME_VERSION=latest

# --- fetch: runs natively on the build host, downloads + verifies the official armv5 release ---
FROM --platform=$BUILDPLATFORM debian:trixie-slim AS fetch
ARG ADGUARDHOME_VERSION
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl tzdata \
 && rm -rf /var/lib/apt/lists/*
WORKDIR /tmp/agh
# Fetched on every build; when its content changes (new release) the layers below are rebuilt.
ADD https://static.adtidy.org/adguardhome/release/version.json /tmp/version.json
RUN set -eu; \
    v="$ADGUARDHOME_VERSION"; \
    if [ "$v" = "latest" ]; then \
      v="$(sed -n 's/.*"version": *"\(v[^"]*\)".*/\1/p' /tmp/version.json | head -n1)"; \
    fi; \
    test -n "$v"; \
    echo "$v" > VERSION; \
    base="https://github.com/AdguardTeam/AdGuardHome/releases/download/${v}"; \
    asset="AdGuardHome_linux_armv5.tar.gz"; \
    curl -fsSL -o "$asset" "$base/$asset"; \
    curl -fsSL -o checksums.txt "$base/checksums.txt"; \
    grep " \./$asset\$" checksums.txt | sed "s# \./# #" | sha256sum -c -; \
    tar -xzf "$asset"; \
    test -x AdGuardHome/AdGuardHome

# --- runtime: ARMv5 busybox (Alpine has no armv5 build) ---
FROM busybox:1.37-glibc
ARG ADGUARDHOME_VERSION
ENV ADGUARDHOME_VERSION=${ADGUARDHOME_VERSION} \
    AGH_WORK_DIR=/opt/adguardhome/work \
    AGH_CONF_DIR=/opt/adguardhome/conf \
    AGH_LOG_LEVEL=info \
    AGH_NO_CHECK_UPDATE=true \
    TZ=UTC
COPY --from=fetch /etc/ssl/certs/ca-certificates.crt /etc/ssl/certs/ca-certificates.crt
COPY --from=fetch /usr/share/zoneinfo /usr/share/zoneinfo
COPY --from=fetch --chmod=0755 /tmp/agh/AdGuardHome/AdGuardHome /opt/adguardhome/AdGuardHome
COPY --from=fetch /tmp/agh/VERSION /opt/adguardhome/VERSION
COPY --chmod=0755 docker/entrypoint.sh /usr/local/bin/entrypoint.sh
LABEL org.opencontainers.image.title="AdGuard Home (ARMv5)" \
      org.opencontainers.image.description="AdGuard Home for linux/arm/v5 devices such as MikroTik routers" \
      org.opencontainers.image.version="${ADGUARDHOME_VERSION}" \
      org.opencontainers.image.licenses="GPL-3.0"
EXPOSE 53/tcp 53/udp 67/udp 68/udp 80/tcp 443/tcp 443/udp 853/tcp 853/udp 3000/tcp 3000/udp 5443/tcp 5443/udp 6060/tcp
# Not the work dir itself: the entrypoint creates work/conf with 0700 as AdGuard Home expects.
WORKDIR /opt/adguardhome
ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
