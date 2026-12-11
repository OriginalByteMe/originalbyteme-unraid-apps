# Headless Paseo daemon (`@getpaseo/server`, with its bundled web UI and the
# `paseo` CLI) for Unraid. amd64 only: Unraid and its Tailscale hook are x86_64.
FROM ubuntu:24.04

# Pinned; .github/workflows/paseo-bump.yml opens a pull request for each release.
ARG PASEO_VERSION=0.21.1
ENV DEBIAN_FRONTEND=noninteractive

# Docker CLI, GitHub CLI and Tailscale come from their vendors' apt repos.
# Tailscale is preinstalled so Unraid's "Use Tailscale" hook skips its own
# download on every start; the hook only needs jq and the two binaries.
# zsh, fish and tmux back the Shell setting; bzip2 unpacks the local speech
# models Paseo downloads on demand.
RUN set -eux; \
    apt-get update; \
    apt-get install -y --no-install-recommends ca-certificates curl jq; \
    install -d -m 0755 /etc/apt/keyrings; \
    curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc; \
    curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg -o /etc/apt/keyrings/github-cli.gpg; \
    curl -fsSL https://pkgs.tailscale.com/stable/ubuntu/noble.noarmor.gpg -o /etc/apt/keyrings/tailscale.gpg; \
    echo "deb [signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu noble stable" > /etc/apt/sources.list.d/docker.list; \
    echo "deb [signed-by=/etc/apt/keyrings/github-cli.gpg] https://cli.github.com/packages stable main" > /etc/apt/sources.list.d/github-cli.list; \
    echo "deb [signed-by=/etc/apt/keyrings/tailscale.gpg] https://pkgs.tailscale.com/stable/ubuntu noble main" > /etc/apt/sources.list.d/tailscale.list; \
    apt-get update; \
    apt-get install -y --no-install-recommends \
      docker-ce-cli gh tailscale libvirt-clients \
      git openssh-client rsync tini procps xz-utils bzip2 unzip zsh fish tmux python3; \
    rm -rf /var/lib/apt/lists/*

# Node for Paseo itself and for agent CLIs installed with npm. Latest 24.x at
# build time, checked against nodejs.org's published sums.
RUN set -eux; \
    base=https://nodejs.org/dist/latest-v24.x; \
    line=$(curl -fsSL "$base/SHASUMS256.txt" | grep 'linux-x64.tar.xz$'); \
    curl -fsSL -o /tmp/node.tar.xz "$base/${line##* }"; \
    echo "${line%% *}  /tmp/node.tar.xz" | sha256sum -c -; \
    tar -xJf /tmp/node.tar.xz -C /usr/local --strip-components=1 --exclude='*/CHANGELOG.md'; \
    rm /tmp/node.tar.xz; \
    node --version

# Bun, which omp and other Bun-based agent CLIs run on. The baseline build also
# runs on CPUs without AVX2, which many NAS boxes have.
RUN set -eux; \
    base=https://github.com/oven-sh/bun/releases/latest/download; \
    line=$(curl -fsSL "$base/SHASUMS256.txt" | grep ' bun-linux-x64-baseline.zip$'); \
    curl -fsSL -o /tmp/bun.zip "$base/bun-linux-x64-baseline.zip"; \
    echo "${line%% *}  /tmp/bun.zip" | sha256sum -c -; \
    unzip -j /tmp/bun.zip '*/bun' -d /usr/local/bin; \
    ln -s bun /usr/local/bin/bunx; \
    rm /tmp/bun.zip; \
    bun --version

# Paseo from npm, which carries the daemon, the web UI it serves and the CLI.
# Paseo publishes no checksum file for its npm packages, so `npm audit
# signatures` checks every installed package against npm's registry signatures
# and, where there is one, its build attestation. The image's own copy, not an
# updated one in the Data folder, so the container's version is the image's.
RUN set -eux; \
    test -n "${PASEO_VERSION}"; \
    install -d /opt/paseo; \
    cd /opt/paseo; \
    npm install --no-audit --no-fund --no-update-notifier "@getpaseo/cli@${PASEO_VERSION}"; \
    npm audit signatures; \
    npm cache clean --force; \
    ln -s /opt/paseo/node_modules/.bin/paseo /usr/local/bin/paseo; \
    test -f /opt/paseo/node_modules/@getpaseo/server/dist/scripts/supervisor-entrypoint.js; \
    test "$(paseo --version)" = "${PASEO_VERSION}"

# The runtime account, already 99:100 (Unraid's nobody:users); the entrypoint
# moves it when PUID/PGID differ. Interactive root bash (Unraid's Console
# button) becomes paseo in paseo's shell after the first-open onboarding, so
# agent logins land in paseo's home; `sh` still gives a root shell.
RUN useradd --no-log-init -u 99 -g users -m -d /home/paseo -s /bin/bash paseo \
 && install -d -o paseo -g users /projects \
 && echo '[ "$(id -u)" = 0 ] && export SHELL="$(getent passwd paseo | cut -d: -f7)" && exec setpriv --reuid="$(id -u paseo)" --regid="$(id -g paseo)" --init-groups onboard --console' >> /etc/bash.bashrc

ENV ONBOARD_APP=paseo \
    HOME=/home/paseo \
    PATH=/home/paseo/.local/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
    NPM_CONFIG_PREFIX=/home/paseo/.local \
    PASEO_HOME=/home/paseo/.paseo \
    PASEO_LISTEN=0.0.0.0:6767 \
    PASEO_WEB_UI_ENABLED=true \
    PUID=99 \
    PGID=100

COPY --chmod=0755 entrypoint.sh /usr/local/bin/entrypoint
COPY --from=common --chmod=0755 onboard /usr/local/bin/onboard
COPY --chmod=0755 onboard-connect /usr/local/lib/onboard/connect
EXPOSE 6767
HEALTHCHECK --interval=30s --timeout=5s --start-period=60s --retries=3 \
  CMD curl -fsS "http://127.0.0.1:${PASEO_LISTEN##*:}/api/health" >/dev/null
ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/entrypoint"]
