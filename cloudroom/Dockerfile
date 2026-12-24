# Headless Cloudroom core (`cloudroom`, the HTTP API that Cloudroom's apps
# connect to) for Unraid. amd64 only: Unraid and its Tailscale hook are x86_64.
FROM ubuntu:24.04 AS build
ENV DEBIAN_FRONTEND=noninteractive

# Pinned; .github/workflows/cloudroom-bump.yml opens a pull request for each core
# release. The commit is the one core-v${CLOUDROOM_VERSION} points to, so a moved
# tag cannot change what gets built.
ARG CLOUDROOM_VERSION=0.1.175
ARG CLOUDROOM_COMMIT=48e3e0ea24fc1d532f95be5be2ea580d8bf45c12

RUN set -eux; \
    apt-get update; \
    apt-get install -y --no-install-recommends build-essential ca-certificates curl git; \
    rm -rf /var/lib/apt/lists/*

# Current stable Rust, as Cloudroom's own CI uses it, from rustup-init checked
# against its published sum.
RUN set -eux; \
    base=https://static.rust-lang.org/rustup/dist/x86_64-unknown-linux-gnu; \
    sum=$(curl -fsSL "$base/rustup-init.sha256" | cut -d' ' -f1); \
    curl -fsSL -o /tmp/rustup-init "$base/rustup-init"; \
    echo "${sum}  /tmp/rustup-init" | sha256sum -c -; \
    chmod +x /tmp/rustup-init; \
    /tmp/rustup-init -y --profile minimal --default-toolchain stable; \
    rm /tmp/rustup-init
ENV PATH=/root/.cargo/bin:$PATH

# The source at the pinned commit, fetched by hash so that it cannot be another one.
WORKDIR /src
RUN set -eux; \
    git init -q .; \
    git fetch -q --depth 1 https://github.com/davidondrej/cloudroom.git "$CLOUDROOM_COMMIT"; \
    git checkout -q FETCH_HEAD

# The build Cloudroom documents (`cargo build --locked --release` in core/). The
# binary reports its version and commit, which must be the pinned ones.
# lean: core 0.1.174 and later embed a macOS guide the public source lacks; drop the stub once it ships.
WORKDIR /src/core
RUN set -eux; \
    [ -e src/gpu/MACOS_SKILL.md ] || echo "The macOS guide is missing from Cloudroom core's public source." > src/gpu/MACOS_SKILL.md; \
    cargo build --locked --release; \
    test "$(target/release/cloudroom --version)" = "cloudroom ${CLOUDROOM_VERSION} ($(printf %.12s "$CLOUDROOM_COMMIT"))"


FROM ubuntu:24.04
ENV DEBIAN_FRONTEND=noninteractive

# Docker CLI, GitHub CLI and Tailscale come from their vendors' apt repos.
# Tailscale is preinstalled so Unraid's "Use Tailscale" hook skips its own
# download on every start; the hook only needs jq and the two binaries.
# procps is the `ps` Cloudroom calls. zsh, fish and tmux back the Shell setting.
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

# `room-cli` is what Cloudroom's agents call (thread, preview, secret and the
# other commands); `cloudroom` is its older name for the same binary.
COPY --from=build /src/core/target/release/cloudroom /usr/local/lib/cloudroom/cloudroom
RUN set -eux; \
    ln -s /usr/local/lib/cloudroom/cloudroom /usr/local/bin/cloudroom; \
    ln -s /usr/local/lib/cloudroom/cloudroom /usr/local/bin/room-cli; \
    cloudroom --version

# Node for agent CLIs installed with npm, for ACP agents run with npx and for
# Cloudroom's command guard. Latest 24.x at build time, checked against
# nodejs.org's published sums.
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

# The runtime account, already 99:100 (Unraid's nobody:users); the entrypoint
# moves it when PUID/PGID differ. Cloudroom keeps its cloud folders in /code, so
# the Projects folder is mounted there, and /projects points at it for the
# shared `onboard clone`. Interactive root bash (Unraid's Console button) becomes
# cloudroom in its shell and walks through the sign-ins on first use, so agent
# logins land in cloudroom's home; `sh` still gives a root shell.
RUN useradd --no-log-init -u 99 -g users -m -d /home/cloudroom -s /bin/bash cloudroom \
 && install -d -m 0700 -o cloudroom -g users /code \
 && ln -s /code /projects \
 && echo '[ "$(id -u)" = 0 ] && export SHELL="$(getent passwd cloudroom | cut -d: -f7)" && exec setpriv --reuid="$(id -u cloudroom)" --regid="$(id -g cloudroom)" --init-groups onboard --console' >> /etc/bash.bashrc

ENV HOME=/home/cloudroom \
    PATH=/home/cloudroom/.local/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
    NPM_CONFIG_PREFIX=/home/cloudroom/.local \
    PUID=99 \
    PGID=100 \
    ONBOARD_APP=cloudroom

COPY --chmod=0755 entrypoint.sh /usr/local/bin/entrypoint
COPY --from=common --chmod=0755 onboard /usr/local/bin/onboard
COPY --chmod=0755 onboard-connect /usr/local/lib/onboard/connect
EXPOSE 9840
ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/entrypoint"]
