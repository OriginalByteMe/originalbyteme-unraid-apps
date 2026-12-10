# Headless Synara (the release's server tarball) for Unraid. amd64 only: Unraid
# and its Tailscale hook are x86_64.
FROM ubuntu:24.04

# Pinned; .github/workflows/synara-bump.yml opens a pull request for each release.
# Synara publishes no checksum file, so the pin carries the SHA-256 GitHub
# recorded for the release's server tarball, and the bump sets both together.
ARG SYNARA_VERSION=2.0.0
ARG SYNARA_SHA256=b313e3da86f01d2390173420b98f25221d05f030131df51a07026679df4306df
ENV DEBIAN_FRONTEND=noninteractive

# Docker CLI, GitHub CLI and Tailscale come from their vendors' apt repos.
# Tailscale is preinstalled so Unraid's "Use Tailscale" hook skips its own
# download on every start; the hook only needs jq and the two binaries.
# zsh, fish and tmux back the Shell setting.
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
      git openssh-client rsync tini procps xz-utils unzip zsh fish tmux python3; \
    rm -rf /var/lib/apt/lists/*

# Node runs Synara and installs agent CLIs with npm; ACP agents run with npx.
# Latest 24.x at build time, checked against nodejs.org's published sums.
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

# The tarball holds only the built server and web app: `npm install --omit=dev`
# fetches the rest. node-pty, which runs the terminals, ships no Linux binary,
# so it is compiled here with a toolchain that is removed again.
RUN set -eux; \
    curl -fsSL -o /tmp/synara.tar.gz "https://github.com/Emanuele-web04/synara/releases/download/v${SYNARA_VERSION}/synara-server-${SYNARA_VERSION}.tar.gz"; \
    echo "${SYNARA_SHA256}  /tmp/synara.tar.gz" | sha256sum -c -; \
    install -d /opt/synara; \
    tar -xzf /tmp/synara.tar.gz -C /opt/synara; \
    rm /tmp/synara.tar.gz; \
    apt-get update; \
    apt-get install -y --no-install-recommends g++ make; \
    (cd /opt/synara && npm install --omit=dev --no-audit --no-fund); \
    apt-get purge -y --auto-remove g++ make; \
    rm -rf /var/lib/apt/lists/* /root/.npm /root/.cache; \
    ln -s /opt/synara/dist/index.mjs /usr/local/bin/synara; \
    synara --version

# The runtime account, already 99:100 (Unraid's nobody:users); the entrypoint
# moves it when PUID/PGID differ. Interactive root bash (Unraid's Console
# button) becomes synara in its shell, so agent logins land in synara's home;
# `sh` still gives a root shell.
RUN useradd --no-log-init -u 99 -g users -m -d /home/synara -s /bin/bash synara \
 && install -d -o synara -g users /projects \
 && echo '[ "$(id -u)" = 0 ] && export SHELL="$(getent passwd synara | cut -d: -f7)" && exec setpriv --reuid="$(id -u synara)" --regid="$(id -g synara)" --init-groups onboard --console' >> /etc/bash.bashrc

# SYNARA_HOME is Synara's data directory, so the server and the CLI in the
# Console read the same state.
ENV HOME=/home/synara \
    SYNARA_HOME=/home/synara/.synara \
    PATH=/home/synara/.local/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
    NPM_CONFIG_PREFIX=/home/synara/.local \
    PUID=99 \
    PGID=100 \
    ONBOARD_APP=synara

WORKDIR /projects
COPY --chmod=0755 entrypoint.sh /usr/local/bin/entrypoint
COPY --chmod=0755 synara-pair /usr/local/bin/synara-pair
COPY --from=common --chmod=0755 onboard /usr/local/bin/onboard
COPY --chmod=0755 onboard-connect /usr/local/lib/onboard/connect
EXPOSE 3773
ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/entrypoint"]
