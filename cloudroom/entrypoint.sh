#!/bin/bash
# Starts as root, so Unraid's "Use Tailscale" hook can run before it, then
# drops to the cloudroom account for everything else.
set -euo pipefail

export USER=cloudroom LOGNAME=cloudroom
log() { echo "[unraid-cloudroom] $*"; }
# Numeric ids: setpriv resolves --regid names as group names, and cloudroom's
# group is "users" or whatever PGID points at.
drop=(setpriv --reuid="$PUID" --regid="$PGID" --init-groups)
as_cr() { "${drop[@]}" "$@"; }
# The image's own build, so the container's version is the image's.
cloudroom=/usr/local/lib/cloudroom/cloudroom

# Files in appdata get the owner Unraid expects (99:100 unless PUID/PGID say otherwise).
if [ "$(id -u cloudroom):$(id -g cloudroom)" != "$PUID:$PGID" ]; then
  getent group "$PGID" >/dev/null || groupadd -g "$PGID" cloudroom
  usermod -o -u "$PUID" -g "$PGID" cloudroom
fi
chown cloudroom "$HOME"
# Docker creates a missing Projects folder as root; an existing share that the
# agents can already write keeps its owner.
as_cr test -w /code || chown cloudroom /code

# Mapped Docker or libvirt sockets: join whatever group owns them.
for sock in /var/run/docker.sock /var/run/libvirt/libvirt-sock; do
  [ -S "$sock" ] || continue
  gid=$(stat -c %g "$sock")
  getent group "$gid" >/dev/null || groupadd -g "$gid" "sock$gid"
  usermod -aG "$gid" cloudroom
  if as_cr test -w "$sock"; then
    log "agents can use $sock (root-equivalent on this server)"
  else
    log "WARNING: $sock is mapped but not writable for its group; agents cannot use it"
  fi
done

# SHELL: bash, zsh or fish, for Cloudroom's terminals and the console.
shell=$(command -v "${SHELL:-bash}" || true)
if ! grep -qxF -- "$shell" /etc/shells; then
  log "WARNING: SHELL=${SHELL:-} is not an installed shell; using bash"
  shell=/bin/bash
fi
usermod -s "$shell" cloudroom >/dev/null # prints "no changes" on every restart
export SHELL=$shell

# OH_MY_ZSH=true: Oh My Zsh in the Data folder, installed once the way its own
# installer does it, keeping any existing ~/.zshrc as ~/.zshrc.pre-oh-my-zsh.
if [ "${OH_MY_ZSH:-false}" = true ] && [ ! -d "$HOME/.oh-my-zsh" ]; then
  if as_cr git clone --quiet --depth 1 https://github.com/ohmyzsh/ohmyzsh.git "$HOME/.oh-my-zsh"; then
    [ ! -s "$HOME/.zshrc" ] || as_cr mv "$HOME/.zshrc" "$HOME/.zshrc.pre-oh-my-zsh"
    as_cr cp "$HOME/.oh-my-zsh/templates/zshrc.zsh-template" "$HOME/.zshrc"
    log "installed Oh My Zsh"
  else
    log "WARNING: could not install Oh My Zsh"
  fi
fi
# Without a ~/.zshrc, zsh opens its first-run questionnaire in every terminal.
case $shell in */zsh) [ -e "$HOME/.zshrc" ] || as_cr touch "$HOME/.zshrc" ;; esac

if [ -n "${GH_TOKEN:-}" ]; then
  as_cr gh auth setup-git || log "WARNING: gh auth setup-git failed; git will not use GH_TOKEN"
fi
[ -z "${GIT_USER_NAME:-}" ] || as_cr git config --global user.name "$GIT_USER_NAME"
[ -z "${GIT_USER_EMAIL:-}" ] || as_cr git config --global user.email "$GIT_USER_EMAIL"

# Tailnet names (*.ts.net) resolve only through Tailscale's resolver at
# 100.100.100.100, and Docker gives the container the host's other DNS servers.
# When the host runs Tailscale, put its resolver first. Without upstream DNS it
# answers SERVFAIL for names outside the tailnet, and glibc then asks the next
# server. The probe asks for nope.invalid, which gets a reply either way.
# Skipped where Docker's own resolver (127.0.0.11) serves container names on a
# custom network.
if ! grep -q '^nameserver 127\.0\.0\.11' /etc/resolv.conf &&
  python3 -c 'import socket; s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); s.settimeout(2); s.sendto(b"\0\7\1\0\0\1\0\0\0\0\0\0\4nope\7invalid\0\0\1\0\1", ("100.100.100.100", 53)); s.recv(512)' 2>/dev/null; then
  servers=$(grep -vx 'nameserver 100.100.100.100' /etc/resolv.conf || true)
  printf 'nameserver 100.100.100.100\n%s\n' "$servers" > /etc/resolv.conf
  log "tailnet names resolve through the host's Tailscale"
fi

# GIT_REPOS: owner/name (GitHub) or full clone URLs, cloned once into /code, the
# folder that sessions started in the Projects root see.
for repo in ${GIT_REPOS:-}; do
  case "$repo" in
    *://* | git@*) url=$repo ;;
    *) url="https://github.com/$repo.git" ;;
  esac
  dir="/code/$(basename "$repo" .git)"
  [ -d "$dir/.git" ] || as_cr git clone --quiet "$url" "$dir" || log "WARNING: could not clone $repo"
done

# AGENTS: agent CLIs, installed once into ~/.local so they persist and update
# themselves. The names map the agents Cloudroom runs (claude, codex, opencode,
# openclaw and pi) plus Gemini and omp for the Console; any other word is taken
# as an npm package name.
declare -A npm_name=(
  [claude]=@anthropic-ai/claude-code [codex]=@openai/codex [gemini]=@google/gemini-cli
  [omp]=@oh-my-pi/pi-coding-agent [openclaw]=openclaw [opencode]=opencode-ai
  [pi]=@earendil-works/pi-coding-agent
)
agents=${AGENTS:-}
for name in ${agents//,/ }; do
  name=${name,,}
  pkg=${npm_name[$name]:-$name}
  [ -d "$HOME/.local/lib/node_modules/$pkg" ] || as_cr npm install --global --silent "$pkg" \
    || log "WARNING: could not install $name ($pkg)"
done

# `docker run <image> <command>` runs that command as cloudroom instead of the server.
[ $# -eq 0 ] || exec "${drop[@]}" "$@"

[[ $PUID =~ ^[1-9][0-9]*$ && $PGID =~ ^[1-9][0-9]*$ ]] ||
  { log "ERROR: PUID and PGID must be numbers other than 0; Cloudroom does not run its agents as root"; exit 1; }
state=$HOME/.cloudroom
as_cr install -d -m 0700 "$state" "$state/history"

# Cloudroom's disk protection wants /code, /tmp, its cache folder and its history
# on one filesystem, and in Docker /tmp and /var/cache are on the container's own.
# Links to folders in the Data folder put them on it. Core follows a link for that
# check, but needs /code itself to be a real folder, so the Projects folder has to
# be on the Data folder's filesystem too, such as both inside one share.
if [ "$(stat -L -c %d /code)" != "$(stat -L -c %d "$HOME")" ]; then
  log "ERROR: Projects (/code) and Data ($HOME) are on different filesystems, so Cloudroom's disk protection would refuse to start; put both inside one share or dataset"
  exit 1
fi
as_cr install -d -m 1777 "$HOME/.tmp"
as_cr find "$HOME/.tmp" -mindepth 1 -delete || true
if [ ! -L /tmp ]; then
  if awk '$2 == "/tmp" || index($2, "/tmp/") == 1 { found = 1 } END { exit !found }' /proc/mounts; then
    log "WARNING: something is mounted at or under /tmp, so Cloudroom's disk protection will refuse to start"
  else
    rm -rf --one-file-system /tmp
    ln -sT "$HOME/.tmp" /tmp
  fi
fi
as_cr install -d -m 0700 "$HOME/.cache/cloudroom-agent"
ln -sfT "$HOME/.cache/cloudroom-agent" /var/cache/cloudroom-agent

# Container mode (core's docs/storage.md#containers): without cgroups Core runs as
# the agents' account and contains their work with signals, which it accepts only
# when the policy calls the container the security boundary. The image has no sudo,
# so agent_sudo here is that acknowledgement and grants nothing. The policy sits in
# a root-owned folder, which Core insists on.
install -d -m 0755 /etc/cloudroom
printf '{"agent_uid":%s,"agent_gid":%s,"cache_dir":"/var/cache/cloudroom-agent","cgroup_root":null,"agent_sudo":true}\n' "$PUID" "$PGID" > /etc/cloudroom/storage.json
chmod 0644 /etc/cloudroom/storage.json
install -d -m 0711 -o "$PUID" -g "$PGID" /run/cloudroom

# CLOUDROOM_TOKEN: the bearer token every API request needs. Left empty, one is
# generated on the first start and kept in the Data folder.
if [ -n "${CLOUDROOM_TOKEN:-}" ]; then
  token_at="the Token setting"
  token_hint="the Token setting"
else
  token_file=$state/token
  # shellcheck disable=SC2016 # $1 is expanded by the inner sh, as the runtime user
  [ -s "$token_file" ] || as_cr sh -c 'umask 077 && python3 -c "import secrets; print(secrets.token_hex(32))" > "$1"' sh "$token_file"
  CLOUDROOM_TOKEN=$(<"$token_file")
  token_at=".cloudroom/token in the Data folder"
  token_hint="run cat ~/.cloudroom/token"
fi
[[ ${#CLOUDROOM_TOKEN} -ge 32 && $CLOUDROOM_TOKEN =~ ^[!-~]+$ ]] ||
  { log "ERROR: the token must be at least 32 visible ASCII characters; clear the Token setting to get a generated one"; exit 1; }
printf 'Cloudroom core on port 9840. API token: %s. Connect the app with this server address: HTTPS through Tailscale, or http://IP:9840.\n' "$token_hint" > /etc/cloudroom/console-hint

# Core starts agents with an empty environment plus the NAME=value lines of this
# file, so GH_TOKEN reaches them (and gh and git's credential helper) only from here.
agent_env=$state/history/environment
# shellcheck disable=SC2016 # $1 is expanded by the inner sh, as the runtime user
{ grep -v '^GH_TOKEN=' "$agent_env" 2>/dev/null || true; [ -z "${GH_TOKEN:-}" ] || printf 'GH_TOKEN=%s\n' "$GH_TOKEN"; } |
  as_cr sh -c 'umask 077 && cat > "$1.new" && mv "$1.new" "$1"' sh "$agent_env"

# Mac access, secret requests and web previews run over Core's own port; this is
# what the upstream installer's `previews.py --tunnel` sets up, minus the accounts
# a container has no use for. Core refuses to start if agent_uid is stale.
as_cr install -d -m 0700 "$state/history/previews"
printf '{"host":null,"socket":"/run/cloudroom/preview.sock","agent_uid":%s,"tunnel":true}\n' "$PUID" |
  as_cr tee "$state/history/previews/setup.json" >/dev/null
for skill in cloud-preview:--preview-skill user-computer:--mac-skill cloud-mac:--mac-skill-stub \
  cloud-secrets:--secrets-skill room-cli:--room-cli-skill director-scan:--director-scan-skill; do
  for base in .agents .codex .pi/agent .claude; do
    as_cr install -d "$HOME/$base/skills/${skill%%:*}"
    "$cloudroom" "${skill#*:}" | as_cr tee "$HOME/$base/skills/${skill%%:*}/SKILL.md" >/dev/null ||
      log "WARNING: could not write the ${skill%%:*} skill"
  done
done

# Core offers an agent once its CLI is installed and its home folder exists (home
# folders are made here, so a first start needs no login). Codex and Pi also need
# the model, and Pi its provider, which core has no default for.
for agent in claude:.claude opencode:.local/share/opencode openclaw:.openclaw; do
  [ ! -x "$HOME/.local/bin/${agent%%:*}" ] || as_cr mkdir -p "$HOME/${agent#*:}"
done
if [ -x "$HOME/.local/bin/codex" ]; then
  if [ -n "${CLOUDROOM_CODEX_MODEL:-${CLOUDROOM_MODEL:-}}" ]; then
    export CLOUDROOM_CODEX_BINARY="$HOME/.local/bin/codex" CLOUDROOM_CODEX_HOME="$HOME/.codex"
  else
    log "Codex is installed but not offered until the Codex model is set"
  fi
fi
if [ -x "$HOME/.local/bin/pi" ]; then
  if [ -n "${CLOUDROOM_PI_PROVIDER:-}" ] && [ -n "${CLOUDROOM_PI_MODEL:-${CLOUDROOM_MODEL:-}}" ]; then
    export CLOUDROOM_PI_BINARY="$HOME/.local/bin/pi" CLOUDROOM_PI_HOME="$HOME/.pi/agent"
    as_cr mkdir -p "$CLOUDROOM_PI_HOME"
  else
    log "Pi is installed but not offered until the Pi provider and model are set"
  fi
fi

export CLOUDROOM_TOKEN CLOUDROOM_LISTEN=0.0.0.0:9840 CLOUDROOM_ALLOW_NON_LOOPBACK_HTTP=1 \
  CLOUDROOM_STORE=self-hosted CLOUDROOM_LOCAL_HISTORY=1 CLOUDROOM_STATE_DIR="$state/history" \
  CLOUDROOM_ACCOUNT_HOME="$HOME" CLOUDROOM_STORAGE_POLICY=/etc/cloudroom/storage.json
# Containers may not allow raising the hard limit.
ulimit -n 524288 2>/dev/null || ulimit -n "$(ulimit -Hn)" 2>/dev/null || true

log "starting Cloudroom core on port 9840; the API token is in ${token_at}"
exec "${drop[@]}" "$cloudroom"
