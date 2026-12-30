FROM ubuntu:24.04

ARG OPENFACTORY_VERSION=1.30.0
ARG OPENFACTORY_COMMIT=cc4bde7b514d332cbfba7aaf19c6be6d2e9d8bb8
ENV DEBIAN_FRONTEND=noninteractive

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
      git openssh-client rsync make tini procps xz-utils unzip zsh fish tmux python3; \
    rm -rf /var/lib/apt/lists/*

RUN set -eux; \
    base=https://nodejs.org/dist/latest-v24.x; \
    line=$(curl -fsSL "$base/SHASUMS256.txt" | grep 'linux-x64.tar.xz$'); \
    curl -fsSL -o /tmp/node.tar.xz "$base/${line##* }"; \
    echo "${line%% *}  /tmp/node.tar.xz" | sha256sum -c -; \
    tar -xJf /tmp/node.tar.xz -C /usr/local --strip-components=1 --exclude='*/CHANGELOG.md'; \
    rm /tmp/node.tar.xz; \
    node --version

RUN set -eux; \
    git init -q /opt/openfactory; \
    cd /opt/openfactory; \
    git fetch -q --depth 1 https://github.com/AgentlyLabs/OpenFactory.git "$OPENFACTORY_COMMIT"; \
    git checkout -q FETCH_HEAD; \
    rm -rf .git assets; \
    ln -s /opt/openfactory/src/cli.mjs /usr/local/bin/openfactory; \
    test "$(openfactory --version)" = "$OPENFACTORY_VERSION"

RUN useradd --no-log-init -u 99 -g users -m -d /home/openfactory -s /bin/bash openfactory \
 && install -d -o openfactory -g users /projects \
 && echo '[ "$(id -u)" = 0 ] && export SHELL="$(getent passwd openfactory | cut -d: -f7)" && cd /projects && exec setpriv --reuid="$(id -u openfactory)" --regid="$(id -g openfactory)" --init-groups onboard --console' >> /etc/bash.bashrc

ENV ONBOARD_APP=openfactory \
    OPENFACTORY_NO_UPDATE_CHECK=1 \
    HOME=/home/openfactory \
    PATH=/home/openfactory/.local/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
    NPM_CONFIG_PREFIX=/home/openfactory/.local \
    LANG=C.UTF-8 \
    PUID=99 \
    PGID=100

COPY --chmod=0755 entrypoint.sh /usr/local/bin/entrypoint
COPY --from=common --chmod=0755 onboard /usr/local/bin/onboard
COPY --chmod=0755 onboard-connect /usr/local/lib/onboard/connect
ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/entrypoint"]
