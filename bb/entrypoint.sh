#!/bin/bash
# Starts as root, so Unraid's "Use Tailscale" hook can run before it, then
# drops to the bb account for everything else.
set -euo pipefail

export USER=bb LOGNAME=bb
log() { echo "[unraid-bb] $*"; }
# Numeric ids: setpriv resolves --regid names as group names, and bb's
# group is "users" or whatever PGID points at.
drop=(setpriv --reuid="$PUID" --regid="$PGID" --init-groups)
as_bb() { "${drop[@]}" "$@"; }
port=38886
# The image's own install, never an update in the Data folder, so the
# container's version is the image's.
bb_app=(bb-app --no-in-app-updates --server-port "$port")
# Unraid passes the settings you left empty as empty strings, and bb takes
# those as values: an empty BB_TELEMETRY stops it from starting.
for var in BB_APP_URL BB_TELEMETRY; do
  [ -n "${!var:-}" ] || unset "$var"
done

# Files in appdata get the owner Unraid expects (99:100 unless PUID/PGID say otherwise).
if [ "$(id -u bb):$(id -g bb)" != "$PUID:$PGID" ]; then
  getent group "$PGID" >/dev/null || groupadd -g "$PGID" bb
  usermod -o -u "$PUID" -g "$PGID" bb
fi
chown bb "$HOME"
# Docker creates a missing Projects folder as root; an existing share that the
# agents can already write keeps its owner.
as_bb test -w /projects || chown bb /projects

# Mapped Docker or libvirt sockets: join whatever group owns them.
for sock in /var/run/docker.sock /var/run/libvirt/libvirt-sock; do
  [ -S "$sock" ] || continue
  gid=$(stat -c %g "$sock")
  getent group "$gid" >/dev/null || groupadd -g "$gid" "sock$gid"
  usermod -aG "$gid" bb
  if as_bb test -w "$sock"; then
    log "agents can use $sock (root-equivalent on this server)"
  else
    log "WARNING: $sock is mapped but not writable for its group; agents cannot use it"
  fi
done

# SHELL: bash, zsh or fish, for bb's terminals and the console.
shell=$(command -v "${SHELL:-bash}" || true)
if ! grep -qxF -- "$shell" /etc/shells; then
  log "WARNING: SHELL=${SHELL:-} is not an installed shell; using bash"
  shell=/bin/bash
fi
usermod -s "$shell" bb >/dev/null # prints "no changes" on every restart
export SHELL=$shell

# OH_MY_ZSH=true: Oh My Zsh in the Data folder, installed once the way its own
# installer does it, keeping any existing ~/.zshrc as ~/.zshrc.pre-oh-my-zsh.
if [ "${OH_MY_ZSH:-false}" = true ] && [ ! -d "$HOME/.oh-my-zsh" ]; then
  if as_bb git clone --quiet --depth 1 https://github.com/ohmyzsh/ohmyzsh.git "$HOME/.oh-my-zsh"; then
    [ ! -s "$HOME/.zshrc" ] || as_bb mv "$HOME/.zshrc" "$HOME/.zshrc.pre-oh-my-zsh"
    as_bb cp "$HOME/.oh-my-zsh/templates/zshrc.zsh-template" "$HOME/.zshrc"
    log "installed Oh My Zsh"
  else
    log "WARNING: could not install Oh My Zsh"
  fi
fi
# Without a ~/.zshrc, zsh opens its first-run questionnaire in every terminal.
case $shell in */zsh) [ -e "$HOME/.zshrc" ] || as_bb touch "$HOME/.zshrc" ;; esac

if [ -n "${GH_TOKEN:-}" ]; then
  as_bb gh auth setup-git || log "WARNING: gh auth setup-git failed; git will not use GH_TOKEN"
fi
[ -z "${GIT_USER_NAME:-}" ] || as_bb git config --global user.name "$GIT_USER_NAME"
[ -z "${GIT_USER_EMAIL:-}" ] || as_bb git config --global user.email "$GIT_USER_EMAIL"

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
repo_dirs=()
for repo in ${GIT_REPOS:-}; do
  case "$repo" in
    *://* | git@*) url=$repo ;;
    *) url="https://github.com/$repo.git" ;;
  esac
  dir="/projects/$(basename "$repo" .git)"
  if [ -d "$dir/.git" ] || as_bb git clone --quiet "$url" "$dir"; then
    repo_dirs+=("$dir")
  else
    log "WARNING: could not clone $repo"
  fi
done

# AGENTS: agent CLIs, installed once into ~/.local so they persist and update
# themselves. The names map the agents bb runs that publish an official npm
# package (bb's other agents install with their vendors' scripts), plus Gemini
# for bb's custom ACP agents; any other word is taken as an npm package name.
declare -A npm_name=(
  [claude]=@anthropic-ai/claude-code [codex]=@openai/codex [gemini]=@google/gemini-cli
  [omp]=@oh-my-pi/pi-coding-agent [opencode]=opencode-ai [pi]=@earendil-works/pi-coding-agent
)
agents=${AGENTS:-}
for name in ${agents//,/ }; do
  name=${name,,}
  pkg=${npm_name[$name]:-$name}
  [ -d "$HOME/.local/lib/node_modules/$pkg" ] || as_bb npm install --global --silent "$pkg" \
    || log "WARNING: could not install $name ($pkg)"
done

# `docker run <image> <command>` runs that command as bb instead of the server.
[ $# -eq 0 ] || exec "${drop[@]}" "$@"

wait_until_ready() { # $1: log file of a bb-app started in the background
  for _ in $(seq 120); do
    grep -q 'bb is ready' "$1" && return
    sleep 1
  done
  return 1
}

# bb only changes its sign-in setting through a running server, so this runs one
# on the container's own loopback address, which nothing outside can reach,
# turns the setting on, and stops it again before the real server listens on
# the network. Sign-in has to be requested through an experiment first, and
# turning that experiment on again later switches sign-in off, which is why the
# experiment is only touched when bb refuses the first attempt.
require_sign_in() {
  local pid out=/tmp/bb-sign-in.log
  "${drop[@]}" "${bb_app[@]}" --server-bind-host 127.0.0.1 >"$out" 2>&1 &
  pid=$!
  if wait_until_ready "$out" &&
    { as_bb bb access require-sign-in on ||
      { as_bb bb settings experiment serverRoutes true && as_bb bb access require-sign-in on; }; } >>"$out" 2>&1; then
    as_bb touch "$marker"
    kill "$pid"
    wait "$pid" || true
    return
  fi
  cat "$out"
  kill "$pid" 2>/dev/null || true
  wait "$pid" || true
  log "ERROR: could not turn on bb's sign-in, so bb is not started; set REQUIRE_SIGN_IN=false to start it without"
  exit 1
}

# bb has no password: unless Require sign-in is on, anyone who can reach the port
# can use bb, which includes running commands on this server. Releases that have
# it get it on at the first start, and what is chosen afterwards in bb's
# Settings, Devices stays. Releases without a `bb access` command can't, so the
# port has to stay on your LAN or tailnet.
marker=$HOME/.bb/unraid-require-sign-in
if [ "${REQUIRE_SIGN_IN:-true}" = false ]; then
  log "WARNING: REQUIRE_SIGN_IN=false, so this start does not turn on bb's sign-in; while it is off, anyone who can reach port $port can use bb"
elif as_bb bb access --help >/dev/null 2>&1; then
  [ -e "$marker" ] || require_sign_in
  log "bb has sign-in: run bb access pair in the Console for a one-time code to enter in the WebUI"
else
  log "WARNING: this bb release has no sign-in, so anyone who can reach port $port can use it, and bb runs commands on this server; keep the port on your LAN or tailnet, never on the internet"
fi

# GIT_REPOS: add each clone to bb as a project, once the server and its machine
# are up, since only the running server can. One bb already lists is left alone.
add_projects() {
  local dir
  for _ in $(seq 120); do
    as_bb bb machine list --json 2>/dev/null | jq -e 'type == "array" and any(.[]; .status == "connected")' >/dev/null 2>&1 && break
    sleep 1
  done
  for dir in "${repo_dirs[@]}"; do
    as_bb bb project list --json | jq -e --arg dir "$dir" 'any(.[]; any(.sources[]?; .path == $dir))' >/dev/null && continue
    if as_bb bb project create --name "$(basename "$dir")" --root "$dir" >/dev/null; then
      log "added $dir to bb"
    else
      log "WARNING: could not add $dir to bb"
    fi
  done
}
[ "${#repo_dirs[@]}" -eq 0 ] || (add_projects &)

log "starting bb on port $port"
exec "${drop[@]}" "${bb_app[@]}" --server-bind-host 0.0.0.0
