#!/bin/bash
set -euo pipefail

export USER=openfactory LOGNAME=openfactory
log() { echo "[unraid-openfactory] $*"; }
drop=(setpriv --reuid="$PUID" --regid="$PGID" --init-groups)
as_openfactory() { "${drop[@]}" "$@"; }

if [ "$(id -u openfactory):$(id -g openfactory)" != "$PUID:$PGID" ]; then
  getent group "$PGID" >/dev/null || groupadd -g "$PGID" openfactory
  usermod -o -u "$PUID" -g "$PGID" openfactory
fi
chown openfactory "$HOME"
as_openfactory test -w /projects || chown openfactory /projects

for sock in /var/run/docker.sock /var/run/libvirt/libvirt-sock; do
  [ -S "$sock" ] || continue
  gid=$(stat -c %g "$sock")
  getent group "$gid" >/dev/null || groupadd -g "$gid" "sock$gid"
  usermod -aG "$gid" openfactory
  if as_openfactory test -w "$sock"; then
    log "agents can use $sock (root-equivalent on this server)"
  else
    log "WARNING: $sock is mapped but not writable for its group; agents cannot use it"
  fi
done

shell=$(command -v "${SHELL:-bash}" || true)
if ! grep -qxF -- "$shell" /etc/shells; then
  log "WARNING: SHELL=${SHELL:-} is not an installed shell; using bash"
  shell=/bin/bash
fi
usermod -s "$shell" openfactory >/dev/null
export SHELL=$shell
case $shell in */zsh) [ -e "$HOME/.zshrc" ] || as_openfactory touch "$HOME/.zshrc" ;; esac

if [ -n "${GH_TOKEN:-}" ]; then
  as_openfactory gh auth setup-git || log "WARNING: gh auth setup-git failed; git will not use GH_TOKEN"
fi
[ -z "${GIT_USER_NAME:-}" ] || as_openfactory git config --global user.name "$GIT_USER_NAME"
[ -z "${GIT_USER_EMAIL:-}" ] || as_openfactory git config --global user.email "$GIT_USER_EMAIL"

as_openfactory onboard clone

declare -A npm_name=(
  [claude]=@anthropic-ai/claude-code [codex]=@openai/codex [gemini]=@google/gemini-cli
  [grok]=@xai-official/grok [opencode]=opencode-ai
)
agents=${AGENTS:-}
for name in ${agents//,/ }; do
  name=${name,,}
  pkg=${npm_name[$name]:-$name}
  [ -d "$HOME/.local/lib/node_modules/$pkg" ] || as_openfactory npm install --global --silent "$pkg" \
    || log "WARNING: could not install $name ($pkg)"
done

[ $# -eq 0 ] || exec "${drop[@]}" "$@"

cd /projects
if [ -d "$HOME/.openfactory/agents" ]; then
  as_openfactory openfactory restart all || log "WARNING: not every worker started again; see: openfactory agents"
fi
log "ready; open the Console and run openfactory"
exec sleep infinity
