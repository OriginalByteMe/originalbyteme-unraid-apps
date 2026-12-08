# Self-hosted Paseo relay (github.com/getpaseo/paseo-relay) for Unraid, built
# from source. amd64 only, like the other images here.
FROM hexpm/elixir:1.20.2-erlang-29.0.2-ubuntu-noble-20260509.1 AS build

# Pinned; .github/workflows/paseo-bump.yml opens a pull request when the
# relay's main branch moves, since it publishes no releases or tags to follow.
# A full commit id: git checks out exactly that, and mix.lock pins every
# dependency by checksum.
ARG PASEO_RELAY_REF=74de39d0498525436fababc49868ddebac6f8d2e
ENV MIX_ENV=prod
RUN set -eux; \
    test "${#PASEO_RELAY_REF}" = 40; \
    apt-get update; \
    apt-get install -y --no-install-recommends ca-certificates git; \
    git init -q /src; \
    cd /src; \
    git fetch -q --depth 1 https://github.com/getpaseo/paseo-relay "$PASEO_RELAY_REF"; \
    git checkout -q FETCH_HEAD; \
    test "$(git rev-parse HEAD)" = "$PASEO_RELAY_REF"
WORKDIR /src
RUN mix local.hex --force && mix local.rebar --force && mix deps.get --only prod \
 && mix compile && mix release

FROM ubuntu:24.04
ENV DEBIAN_FRONTEND=noninteractive
RUN set -eux; \
    apt-get update; \
    apt-get install -y --no-install-recommends ca-certificates curl libsctp1 libstdc++6 openssl tini; \
    rm -rf /var/lib/apt/lists/*
COPY --from=build /src/_build/prod/rel/paseo_relay /app
WORKDIR /app

# Unraid's nobody:users. The relay keeps no state, so it needs no PUID/PGID and
# no data folder, and the Console opens as that account. The release writes
# only to HOME and RELEASE_TMP, both /tmp here.
RUN useradd --no-log-init -u 99 -g users -M -d /nonexistent -s /usr/sbin/nologin relay \
 && echo 'echo "Paseo relay: /health, /ready and /metrics are on its port; point a Paseo daemon at it with PASEO_RELAY_ENDPOINT=<server>:<port>"' >> /etc/bash.bashrc
USER relay

ENV HOME=/tmp \
    RELEASE_TMP=/tmp \
    PASEO_RELAY_HOST=0.0.0.0 \
    PASEO_RELAY_PORT=4000

COPY --chmod=0755 entrypoint.sh /usr/local/bin/entrypoint
EXPOSE 4000
HEALTHCHECK --interval=30s --timeout=5s --start-period=30s --retries=3 \
  CMD curl -fsS "http://127.0.0.1:${PASEO_RELAY_PORT}/health" >/dev/null
ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/entrypoint"]
