# Headless bb (`bb-app`, getbb.app) for Unraid. amd64 only: Unraid and its
# Tailscale hook are x86_64.
FROM ubuntu:24.04

# Pinned; .github/workflows/bb-bump.yml opens a pull request for each release.
ARG BB_VERSION=0.52.0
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

# Node, which bb runs on and which agent CLIs installed with npm need.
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

# bb from npm into the image, not into the Data folder, so the container's
# version is the image's; the entrypoint starts it with in-app updates off. npm
# checks the tarball against the registry's SHA-512, and `npm audit signatures`
# checks the registry signatures and the build provenance bb publishes it with.
# bb's native parts (SQLite, the terminal, the file watcher) build in install
# scripts, which npm skips for a project unless allowScripts names the package,
# as bb's own installer does; `require` proves they loaded.
RUN set -eux; \
    install -d /opt/bb; \
    cd /opt/bb; \
    echo '{"private":true,"allowScripts":{"better-sqlite3":true,"node-pty":true,"@parcel/watcher":true}}' > package.json; \
    npm install --no-fund --no-audit "bb-app@${BB_VERSION}"; \
    npm audit signatures; \
    node -e "const Database = require('better-sqlite3'); new Database(':memory:').close(); require('node-pty'); require('@parcel/watcher')"; \
    for cmd in bb bb-app; do ln -s "/opt/bb/node_modules/.bin/$cmd" "/usr/local/bin/$cmd"; done; \
    test "$(bb --version)" = "${BB_VERSION}"

# The runtime account, already 99:100 (Unraid's nobody:users); the entrypoint
# moves it when PUID/PGID differ. Interactive root bash (Unraid's Console
# button) becomes bb in its shell, so agent logins and `bb access pair` land in
# bb's home; `sh` still gives a root shell.
RUN useradd --no-log-init -u 99 -g users -m -d /home/bb -s /bin/bash bb \
 && install -d -o bb -g users /projects \
 && echo '[ "$(id -u)" = 0 ] && export SHELL="$(getent passwd bb | cut -d: -f7)" && exec setpriv --reuid="$(id -u bb)" --regid="$(id -g bb)" --init-groups onboard --console' >> /etc/bash.bashrc

ENV HOME=/home/bb \
    PATH=/home/bb/.local/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
    NPM_CONFIG_PREFIX=/home/bb/.local \
    ONBOARD_APP=bb \
    PUID=99 \
    PGID=100

COPY --chmod=0755 entrypoint.sh /usr/local/bin/entrypoint
COPY --from=common --chmod=0755 onboard /usr/local/bin/onboard
COPY --chmod=0755 onboard-connect /usr/local/lib/onboard/connect
EXPOSE 38886
ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/entrypoint"]
