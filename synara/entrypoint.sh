#!/bin/bash
# Starts as root, so Unraid's "Use Tailscale" hook can run before it, then
# drops to the synara account for everything else.
set -euo pipefail

export USER=synara LOGNAME=synara
log() { echo "[unraid-synara] $*"; }
# Numeric ids: setpriv resolves --regid names as group names, and synara's
# group is "users" or whatever PGID points at.
drop=(setpriv --reuid="$PUID" --regid="$PGID" --init-groups)
as_synara() { "${drop[@]}" "$@"; }

# Files in appdata get the owner Unraid expects (99:100 unless PUID/PGID say otherwise).
if [ "$(id -u synara):$(id -g synara)" != "$PUID:$PGID" ]; then
  getent group "$PGID" >/dev/null || groupadd -g "$PGID" synara
  usermod -o -u "$PUID" -g "$PGID" synara
fi
chown synara "$HOME"
# Docker creates a missing Projects folder as root; an existing share that the
# agents can already write keeps its owner.
as_synara test -w /projects || chown synara /projects

# Mapped Docker or libvirt sockets: join whatever group owns them.
for sock in /var/run/docker.sock /var/run/libvirt/libvirt-sock; do
  [ -S "$sock" ] || continue
  gid=$(stat -c %g "$sock")
  getent group "$gid" >/dev/null || groupadd -g "$gid" "sock$gid"
  usermod -aG "$gid" synara
  if as_synara test -w "$sock"; then
    log "agents can use $sock (root-equivalent on this server)"
  else
    log "WARNING: $sock is mapped but not writable for its group; agents cannot use it"
  fi
done

# SHELL: bash, zsh or fish, for Synara's terminals and the console.
shell=$(command -v "${SHELL:-bash}" || true)
if ! grep -qxF -- "$shell" /etc/shells; then
  log "WARNING: SHELL=${SHELL:-} is not an installed shell; using bash"
  shell=/bin/bash
fi
usermod -s "$shell" synara >/dev/null # prints "no changes" on every restart
export SHELL=$shell

# OH_MY_ZSH=true: Oh My Zsh in the Data folder, installed once the way its own
# installer does it, keeping any existing ~/.zshrc as ~/.zshrc.pre-oh-my-zsh.
if [ "${OH_MY_ZSH:-false}" = true ] && [ ! -d "$HOME/.oh-my-zsh" ]; then
  if as_synara git clone --quiet --depth 1 https://github.com/ohmyzsh/ohmyzsh.git "$HOME/.oh-my-zsh"; then
    [ ! -s "$HOME/.zshrc" ] || as_synara mv "$HOME/.zshrc" "$HOME/.zshrc.pre-oh-my-zsh"
    as_synara cp "$HOME/.oh-my-zsh/templates/zshrc.zsh-template" "$HOME/.zshrc"
    log "installed Oh My Zsh"
  else
    log "WARNING: could not install Oh My Zsh"
  fi
fi
# Without a ~/.zshrc, zsh opens its first-run questionnaire in every terminal.
case $shell in */zsh) [ -e "$HOME/.zshrc" ] || as_synara touch "$HOME/.zshrc" ;; esac

if [ -n "${GH_TOKEN:-}" ]; then
  as_synara gh auth setup-git || log "WARNING: gh auth setup-git failed; git will not use GH_TOKEN"
fi
[ -z "${GIT_USER_NAME:-}" ] || as_synara git config --global user.name "$GIT_USER_NAME"
[ -z "${GIT_USER_EMAIL:-}" ] || as_synara git config --global user.email "$GIT_USER_EMAIL"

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

# GIT_REPOS: owner/name (GitHub) or full clone URLs, cloned once into /projects.
for repo in ${GIT_REPOS:-}; do
  case "$repo" in
    *://* | git@*) url=$repo ;;
    *) url="https://github.com/$repo.git" ;;
  esac
  dir="/projects/$(basename "$repo" .git)"
  [ -d "$dir/.git" ] || as_synara git clone --quiet "$url" "$dir" || log "WARNING: could not clone $repo"
done

# AGENTS: agent CLIs, installed once into ~/.local so they persist and update
# themselves. The names map Synara's providers that publish an official npm
# package, plus omp; any other word is taken as an npm package name.
declare -A npm_name=(
  [claude]=@anthropic-ai/claude-code [codex]=@openai/codex
  [omp]=@oh-my-pi/pi-coding-agent [opencode]=opencode-ai [pi]=@earendil-works/pi-coding-agent
)
agents=${AGENTS:-}
for name in ${agents//,/ }; do
  name=${name,,}
  pkg=${npm_name[$name]:-$name}
  [ -d "$HOME/.local/lib/node_modules/$pkg" ] || as_synara npm install --global --silent "$pkg" \
    || log "WARNING: could not install $name ($pkg)"
done

# `docker run <image> <command>` runs that command as synara instead of the server.
[ $# -eq 0 ] || exec "${drop[@]}" "$@"

# Synara refuses to listen beyond localhost without an auth token. The token
# only switches sign-in on: browsers get in through the one-time pairing link
# (synara-pair), and the token is no login. An empty setting gets a random one,
# kept in the Data folder so it stays the same across restarts.
token_file=$SYNARA_HOME/unraid/auth-token
if [ -z "${SYNARA_AUTH_TOKEN:-}" ]; then
  if [ ! -s "$token_file" ]; then
    as_synara install -d -m 0700 "${token_file%/*}"
    od -An -N24 -tx1 /dev/urandom | tr -d ' \n' | (umask 077 && as_synara tee "$token_file" >/dev/null)
    log "generated an Auth token in $token_file"
  fi
  SYNARA_AUTH_TOKEN=$(<"$token_file")
fi
export SYNARA_AUTH_TOKEN

# An empty template field arrives as an empty variable, which Synara rejects as
# an invalid URL or boolean instead of treating it as unset.
[ -n "${SYNARA_PUBLIC_URL:-}" ] || unset SYNARA_PUBLIC_URL
[ -n "${SYNARA_ALLOW_INSECURE_REMOTE:-}" ] || unset SYNARA_ALLOW_INSECURE_REMOTE

log "starting Synara on port 3773; run synara-pair in the Console for a pairing link"
exec "${drop[@]}" synara --no-browser --host 0.0.0.0 --port 3773 --home-dir "$SYNARA_HOME"
