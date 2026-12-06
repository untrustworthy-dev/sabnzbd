ARG BASE_IMAGE=cgr.dev/chainguard/wolfi-base:latest

#=============#
# Build Stage #
#=============#
FROM ${BASE_IMAGE} AS build_unrar
LABEL stage=build

# unrar isn't on GitHub, so duck can't track it: pinned here instead.
ARG UNRAR_URL=https://www.rarlab.com/rar/unrarsrc-7.3.2.tar.gz
ARG UNRAR_SHA256=f61a1160d6e2ebbda2ad353c8e82f62ab4312f97fde23c6c2c982d25e0014f99

WORKDIR /build

RUN --mount=type=cache,target=/var/cache,sharing=locked apk upgrade && apk add bash ca-certificates curl gcc make

SHELL ["/bin/bash", "-c"]

RUN <<ENDRUN
set -uex
umask 0022
curl -fqsSL -o unrar.tar.gz "${UNRAR_URL}"
echo "${UNRAR_SHA256}  unrar.tar.gz" | sha256sum -c -
mkdir unrar
tar -xzf unrar.tar.gz -C unrar --strip-components=1
make -C unrar -j$(getconf _NPROCESSORS_ONLN) unrar
strip --strip-unneeded unrar/unrar
unrar/unrar | grep -q 'Alexander Roshal'
ENDRUN

FROM ${BASE_IMAGE} AS build_sabnzbd
LABEL stage=build

WORKDIR /build

RUN --mount=type=cache,target=/var/cache,sharing=locked apk upgrade && apk add bash ca-certificates curl jq python-3.14 py3.14-pip

SHELL ["/bin/bash", "-c"]

# No compiler in this stage: every compiled requirement must come from a wheel.
RUN --mount=type=bind,source=.github/dependency-versions.json,target=/build/dv.json \
    --mount=type=bind,source=scripts/fetch-dep.sh,target=/usr/local/bin/fetch-dep <<ENDRUN
set -uex
umask 0022
fetch-dep sabnzbd
python3.14 -m venv --without-pip /opt/venv
python3.14 -m pip --python /opt/venv/bin/python install --no-cache-dir --no-deps -r sabnzbd/requirements.txt
ENDRUN

#===============#
# Runtime Stage #
#===============#
FROM ${BASE_IMAGE} AS sabnzbd
ARG SOURCE_DATE_EPOCH=0

RUN --mount=type=cache,target=/var/cache,sharing=locked \
    --mount=type=bind,from=build_sabnzbd,source=/build/sabnzbd,target=/mnt/sabnzbd \
    --mount=type=bind,from=build_sabnzbd,source=/opt/venv,target=/mnt/venv \
    --mount=type=bind,from=build_unrar,source=/build/unrar/unrar,target=/mnt/unrar \
    --mount=type=bind,source=files,target=/mnt/files <<ENDRUN
set -uex
umask 0022
apk add --no-interactive 7zip curl libcurl-minimal libstdc++ python-3.14 tzdata
mkdir -p /opt/sabnzbd /opt/venv
cp -a /mnt/sabnzbd/. /opt/sabnzbd
cp -a /mnt/venv/. /opt/venv
cp /mnt/unrar /usr/local/bin/unrar
cp -a /mnt/files/. /
find /entry.d -type f -regex '.*\.\(sh\|envsh\)$' -print0 | xargs -r0 chmod +x
chmod +x /entry.sh /healthcheck.sh /usr/local/bin/unrar
mkdir -p /config
chmod 700 /config
chown nonroot:nonroot /config
find / -xdev -exec touch -hd "@${SOURCE_DATE_EPOCH}" {} + || true
ENDRUN

ENV APP_BIN=python \
    HOME=/config \
    PATH="/opt/venv/bin:$PATH" \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    URL_BASE= \
    SABNZBD_HOST_WHITELIST=localhost,sabnzbd
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=5s --start-period=90s --retries=5 \
  CMD [ "/healthcheck.sh" ]
VOLUME [ "/config", "/downloads" ]
USER nonroot
ENTRYPOINT [ "/entry.sh" ]
CMD [ "/opt/venv/bin/python", "/opt/sabnzbd/SABnzbd.py", "--server", "0.0.0.0:8080", "--browser", "0", "--config-file", "/config/sabnzbd.ini", "--logging", "1" ]
