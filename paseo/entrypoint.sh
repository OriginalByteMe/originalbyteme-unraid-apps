#!/bin/bash
# Starts as root, so Unraid's "Use Tailscale" hook can run before it, then
# drops to the paseo account for everything else.
set -euo pipefail

export USER=paseo LOGNAME=paseo
log() { echo "[unraid-paseo] $*"; }
# Numeric ids: setpriv resolves --regid names as group names, and paseo's
# group is "users" or whatever PGID points at.
drop=(setpriv --reuid="$PUID" --regid="$PGID" --init-groups)
as_paseo() { "${drop[@]}" "$@"; }
# The image's own build, not an update copy in the Data folder, so the
# container's version is the image's.
server=/opt/paseo/node_modules/@getpaseo/server/dist/scripts/supervisor-entrypoint.js

# Unraid passes a setting left empty as an empty variable. Paseo would read an
# empty PASEO_RELAY_ENDPOINT as the endpoint and an empty PASEO_RELAY_USE_TLS
# as off, instead of using their defaults.
while read -r var; do
  [ -n "${!var}" ] || unset "$var"
done < <(compgen -e | grep '^PASEO_' || true)

# Files in appdata get the owner Unraid expects (99:100 unless PUID/PGID say otherwise).
if [ "$(id -u paseo):$(id -g paseo)" != "$PUID:$PGID" ]; then
  getent group "$PGID" >/dev/null || groupadd -g "$PGID" paseo
  usermod -o -u "$PUID" -g "$PGID" paseo
fi
chown paseo "$HOME"
# Docker creates a missing Projects folder as root; an existing share that the
# agents can already write keeps its owner.
as_paseo test -w /projects || chown paseo /projects

# Mapped Docker or libvirt sockets: join whatever group owns them.
for sock in /var/run/docker.sock /var/run/libvirt/libvirt-sock; do
  [ -S "$sock" ] || continue
  gid=$(stat -c %g "$sock")
  getent group "$gid" >/dev/null || groupadd -g "$gid" "sock$gid"
  usermod -aG "$gid" paseo
  if as_paseo test -w "$sock"; then
    log "agents can use $sock (root-equivalent on this server)"
  else
    log "WARNING: $sock is mapped but not writable for its group; agents cannot use it"
  fi
done

# SHELL: bash, zsh or fish, for Paseo's terminals and the console.
shell=$(command -v "${SHELL:-bash}" || true)
if ! grep -qxF -- "$shell" /etc/shells; then
  log "WARNING: SHELL=${SHELL:-} is not an installed shell; using bash"
  shell=/bin/bash
fi
usermod -s "$shell" paseo >/dev/null # prints "no changes" on every restart
export SHELL=$shell

# OH_MY_ZSH=true: Oh My Zsh in the Data folder, installed once the way its own
# installer does it, keeping any existing ~/.zshrc as ~/.zshrc.pre-oh-my-zsh.
if [ "${OH_MY_ZSH:-false}" = true ] && [ ! -d "$HOME/.oh-my-zsh" ]; then
  if as_paseo git clone --quiet --depth 1 https://github.com/ohmyzsh/ohmyzsh.git "$HOME/.oh-my-zsh"; then
    [ ! -s "$HOME/.zshrc" ] || as_paseo mv "$HOME/.zshrc" "$HOME/.zshrc.pre-oh-my-zsh"
    as_paseo cp "$HOME/.oh-my-zsh/templates/zshrc.zsh-template" "$HOME/.zshrc"
    log "installed Oh My Zsh"
  else
    log "WARNING: could not install Oh My Zsh"
  fi
fi
# Without a ~/.zshrc, zsh opens its first-run questionnaire in every terminal.
case $shell in */zsh) [ -e "$HOME/.zshrc" ] || as_paseo touch "$HOME/.zshrc" ;; esac

if [ -n "${GH_TOKEN:-}" ]; then
  as_paseo gh auth setup-git || log "WARNING: gh auth setup-git failed; git will not use GH_TOKEN"
fi
[ -z "${GIT_USER_NAME:-}" ] || as_paseo git config --global user.name "$GIT_USER_NAME"
[ -z "${GIT_USER_EMAIL:-}" ] || as_paseo git config --global user.email "$GIT_USER_EMAIL"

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
  if [ -d "$dir/.git" ] || as_paseo git clone --quiet "$url" "$dir"; then
    repo_dirs+=("$dir")
  else
    log "WARNING: could not clone $repo"
  fi
done

# AGENTS: agent CLIs, installed once into ~/.local so they persist and update
# themselves. The names map the agents Paseo supports that publish an official
# npm package: its native providers, plus the ACP agents from its catalog; any
# other word is taken as an npm package name.
declare -A npm_name=(
  [amp]=@ampcode/cli [auggie]=@augmentcode/auggie [autohand]=autohand-cli
  [claude]=@anthropic-ai/claude-code [cline]=cline [codebuddy]=@tencent-ai/codebuddy-code
  [codex]=@openai/codex [copilot]=@github/copilot [gemini]=@google/gemini-cli
  [kilo]=@kilocode/cli [kimi]=@moonshot-ai/kimi-code [minimax]=@minimax-ai/code
  [omp]=@oh-my-pi/pi-coding-agent [opencode]=opencode-ai
  [pi]=@earendil-works/pi-coding-agent [qwen]=@qwen-code/qwen-code
)
agents=${AGENTS:-}
for name in ${agents//,/ }; do
  name=${name,,}
  pkg=${npm_name[$name]:-$name}
  [ -d "$HOME/.local/lib/node_modules/$pkg" ] || as_paseo npm install --global --silent "$pkg" \
    || log "WARNING: could not install $name ($pkg)"
done

# `docker run <image> <command>` runs that command as paseo instead of the daemon.
[ $# -eq 0 ] || exec "${drop[@]}" "$@"

# PASEO_PASSWORD: what the web UI, the apps and the CLI sign in with. Left
# empty, one is generated on the first start and kept in the Data folder, so
# updates keep it. Only its location is logged.
password_file=$HOME/.paseo-password
if [ -n "${PASEO_PASSWORD:-}" ]; then
  signin='sign in with the PASEO_PASSWORD you set'
else
  # shellcheck disable=SC2016 # $1 is expanded by the inner sh, as the runtime user
  [ -s "$password_file" ] ||
    as_paseo sh -c 'umask 077 && head -c 24 /dev/urandom | base64 | tr "+/" "-_" > "$1"' sh "$password_file"
  PASEO_PASSWORD=$(<"$password_file")
  export PASEO_PASSWORD
  signin='sign in with the password from: cat ~/.paseo-password'
  log "PASEO_PASSWORD is empty, so the sign-in password is the one generated on first start, in .paseo-password in the Data folder"
fi
# Shown by /etc/bash.bashrc when the Console opens.
echo "Paseo: open http://<server>:6767 and $signin. For the phone app over a relay, run: paseo daemon pair --relay" > /etc/paseo-hint

# Add the cloned repos to Paseo's project list once the daemon answers. The CLI
# finds the daemon through PASEO_HOME and its local credential, so it needs no
# password. A repo that is already a project is left alone.
register_repos() {
  local dir known err
  for dir in "${repo_dirs[@]}"; do
    for _ in $(seq 90); do
      if known=$(as_paseo paseo project ls --json 2>/dev/null) && grep -qF "\"$dir\"" <<<"$known"; then
        continue 2
      fi
      if err=$(as_paseo paseo project create "$dir" --json 2>&1 >/dev/null); then
        log "added $dir to Paseo"
        continue 2
      fi
      sleep 2
    done
    log "WARNING: could not add $dir to Paseo: $err"
  done
}
[ ${#repo_dirs[@]} -eq 0 ] || register_repos &

log "starting Paseo on port 6767; $signin"
exec "${drop[@]}" node "$server"
