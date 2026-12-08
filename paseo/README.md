# unraid-paseo

An unofficial Unraid template and Docker image for
[Paseo](https://paseo.sh) ([source](https://github.com/getpaseo/paseo)), the
open-source environment for running coding agents such as Claude Code, Codex,
Copilot, OpenCode and Pi, each in its own worktree. The container runs the Paseo
daemon with its bundled web UI, so the agents, projects, worktrees and terminals
live on your server while the Paseo web, desktop and phone apps connect to it.
This project is not affiliated with Paseo.

Paseo publishes its own image, `ghcr.io/getpaseo/paseo`, which carries no agent
CLIs and runs as uid 1000. This one is built for Unraid's habits instead, and is
rebuilt whenever Paseo publishes a release so the daemon stays in step with the
Paseo apps.

## What this image adds to Paseo

- Starts the daemon as Unraid's usual 99:100 account, behind a password. Leave
  the password empty and one is generated on the first start.
- Installs agent CLIs by name, for example `claude codex`, into the Data folder
  so they survive updates.
- Clones a list of GitHub repositories into a Projects folder and adds them to
  Paseo as projects.
- Offers bash, zsh with optional Oh My Zsh, or fish for the terminals, plus tmux.
- Works with Unraid's **Use Tailscale** switch, so any device on your tailnet can
  connect, over HTTPS too.
- Can hand the agents the Docker or libvirt socket, so they can run their own
  containers and VMs.
- Ships rsync next to git and ssh, so agents can copy files to and from other
  machines.
- Can connect the daemon to a relay of your own, the **Paseo Relay** template
  next to this one, instead of Paseo's public relay, so phones reach it without
  you opening its port. See [Relay](#relay).

## Getting started

1. **Install the template.** Until it is in Community Apps, copy it onto the
   flash drive from the Unraid terminal:

   ```sh
   curl -fsSL -o /boot/config/plugins/dockerMan/templates-user/my-Paseo.xml \
     https://raw.githubusercontent.com/OriginalByteMe/originalbyteme-unraid-apps/main/templates/paseo.xml
   ```

   Then on the Docker tab choose **Add Container** and pick **Paseo** from the
   user templates.
2. **Point Projects at your code.** The default is a folder inside appdata; any
   share works.
3. **List your repositories.** Put them under **Repositories** as `owner/name`,
   and fill in **GitHub token** if any are private. They are cloned and added to
   Paseo on the first start, so your projects are waiting when you connect.
4. **Pick your agents and shell**, for example `claude codex` under **Agents**,
   and `zsh` with **Oh My Zsh** set to `true`.
5. **Choose a password**, or leave **Password** empty. See
   [Signing in](#signing-in).
6. **Apply and connect.** Click the container's **WebUI**
   (`http://<server>:6767`) and sign in. In the desktop or phone app, choose
   **Settings → Add host → Direct connection**, enter the server's address and
   port 6767, leave **Use SSL** off, and enter the password.
7. **Sign in from the Console.** The first time you open it, the Console walks
   through GitHub (by device code), each installed agent, where the web UI
   password is, and an optional relay pairing link for the phone app. Answer `n`
   to skip a step; run `onboard` to go through it again. Logins are kept in the
   Data folder, so updates don't log you out. Restart the container after
   installing an agent from the Console, so Paseo finds it.

## Signing in

Every connection needs the password: the web UI, the apps, the CLI, and phones
connected through a relay (which send it inside their encrypted channel, so the
relay never sees it). Only the web UI's own page files and `/api/health` load
without it.

- **A password you set.** Fill in **Password** (`PASEO_PASSWORD`, at most 72
  bytes). It is applied again on every start.
- **A generated password.** With **Password** empty, the first start writes a
  random one to `.paseo-password` in the Data folder and keeps using it. Read it
  in the Console with `cat ~/.paseo-password`. The container log says where it
  is, but never prints it. The Console's first-open walkthrough also tells you
  where to find it.

The password protects access, not the traffic: over plain `http://` on your LAN
it is sent unencrypted. Use Tailscale, a VPN, an HTTPS reverse proxy or a relay
for anything beyond a network you trust.

**403 Invalid Host header.** Paseo only answers to IP addresses, `localhost` and
the names in **Hostnames** (`PASEO_HOSTNAMES`), to block DNS rebinding. If you
reach it by a name such as `tower` or `tower.local`, add that name there as a
comma-separated list. A leading dot allows the name and everything under it. The
default `.ts.net` covers Tailscale's HTTPS names.

## Relay

Paseo's relay lets a phone or browser reach the daemon with no VPN and no port
forwarding. Traffic is end-to-end encrypted between the app and the daemon. It is
off until you turn it on, from the Console's walkthrough (or by hand):

```sh
paseo daemon pair --relay
```

That turns the relay on, saves the choice in the Data folder, and prints a
pairing link and QR code. Open the link on the phone, or scan the code, then
enter the password. Without any relay settings it uses Paseo's public relay,
`relay.paseo.sh`.

To use a relay of your own, install the **Paseo Relay** template
([paseo-relay/README.md](../paseo-relay/README.md)) and fill in these settings:

| Setting | Variable | What it does |
|---|---|---|
| Relay enabled | `PASEO_RELAY_ENABLED` | `true` connects at every start. Leave it empty to switch the relay on and off from the app or with `paseo daemon pair --relay` instead; a value here wins over those |
| Relay address | `PASEO_RELAY_ENDPOINT` | `host:port` the daemon connects to, for example `192.168.1.10:4000` |
| Relay public address | `PASEO_RELAY_PUBLIC_ENDPOINT` | `host:port` phones dial, put into the pairing link, when it differs, for example `relay.example.com:443` behind a reverse proxy |
| Relay uses TLS | `PASEO_RELAY_USE_TLS` | `true` for `wss://`. Empty is `false` for a custom address |
| Relay public address uses TLS | `PASEO_RELAY_PUBLIC_USE_TLS` | `true` for `wss://`. Empty follows the setting above. The hosted web app at app.paseo.sh needs `true` |

Restart the container after changing them, then run `paseo daemon pair` for a
new link. The link carries the public address, so it must be one the phone can
reach.

## Tips

- **Get your repositories in early.** Fill in **Repositories** before the first
  start. Adding one later and applying clones only the new one; existing clones
  are never touched or deleted. You can also `git clone` into `/projects` from
  the Console and add it in Paseo, or with `paseo project create /projects/NAME`.
- **Use `owner/name` or HTTPS URLs with a GitHub token.** The token is set up
  for both git and `gh`, so agents can push and open pull requests. SSH URLs
  need a key in `~/.ssh` (in the Data folder) and github.com in `known_hosts`;
  running `ssh -T git@github.com` once from the Console adds it.
- **Set Git user name and email** in the advanced view, so the agents' commits
  carry your name.
- **Keep Data and Projects on a fast pool.** Worktrees, `node_modules` and agent
  logs are lots of small files, which a cache pool or SSD handles far better
  than the parity array.
- **Cap its memory** by adding `--memory=8g` to **Extra Parameters**, so one
  runaway build can't starve the rest of the server.
- **Name the host.** Paseo shows the container's hostname, a random ID unless you
  add `--hostname=NAME` to **Extra Parameters**.
- **Turn off key expiry** for the `paseo` machine in the Tailscale admin
  console, or it drops off your tailnet after 180 days.

## Settings

| Setting | Variable | What it does |
|---|---|---|
| Paseo port | 6767 | Port the web UI and the apps connect to |
| Data | `/home/paseo` | Agents, projects, settings, daemon keys, agent logins, shell settings and the generated password |
| Projects | `/projects` | Your repositories. Point it at any share |
| Password | `PASEO_PASSWORD` | What everything signs in with. Empty generates one on the first start |
| Hostnames | `PASEO_HOSTNAMES` | DNS names Paseo answers to, besides IP addresses and `localhost`. `.ts.net` by default |
| Relay settings | `PASEO_RELAY_*` | See [Relay](#relay) |
| GitHub token | `GH_TOKEN` | Used by git and `gh` for clones, pushes and pull requests |
| Repositories | `GIT_REPOS` | Space-separated `owner/name` or clone URLs, cloned once into `/projects` and added to Paseo |
| Agents | `AGENTS` | Agent CLIs installed once into the Data folder; they update themselves from there. See the list below |
| Shell | `SHELL` | `bash`, `zsh` or `fish` for Paseo's terminals and the console. `tmux` is installed too |
| Oh My Zsh | `OH_MY_ZSH` | `true` installs Oh My Zsh into the Data folder on the next start, keeping an existing `.zshrc` as `.zshrc.pre-oh-my-zsh` |
| Git user name / email | `GIT_USER_NAME`, `GIT_USER_EMAIL` | Identity on the agents' commits |
| Docker socket | `/var/run/docker.sock` | Off unless you fill it in. See below |
| libvirt socket | `/var/run/libvirt/libvirt-sock` | Off unless you fill it in. See below |
| PUID / PGID | `PUID`, `PGID` | Account the agents run as, 99:100 by default like other Unraid apps |

Paseo reads many more `PASEO_*` variables, listed in its
[configuration guide](https://paseo.sh/docs/configuration); add one with **Add
another Path, Port, Variable, Label or Device** if you need it. The image sets
`PASEO_LISTEN` to `0.0.0.0:6767`; keep that and change the port in the template.
Empty `PASEO_*` settings are dropped rather than passed on as empty values.

The agents run as that unprivileged account. The Console button drops you into
its shell too; use `sh` instead of `bash` if you need root inside the container.
The `paseo` CLI is in the Console's `PATH`; it finds the daemon on its own and
needs no password there.

## Agents

**Agents** takes these names, each installed from its vendor's official npm
package; any other word is installed as an npm package of that name. Node and
Bun are both in the image, so Bun-based CLIs such as omp run too.

| Name | npm package | In Paseo |
|---|---|---|
| `claude` | `@anthropic-ai/claude-code` | Provider |
| `codex` | `@openai/codex` | Provider |
| `copilot` | `@github/copilot` | Provider |
| `opencode` | `opencode-ai` | Provider |
| `pi` | `@earendil-works/pi-coding-agent` | Provider |
| `omp` | `@oh-my-pi/pi-coding-agent` | Provider, off by default |
| `gemini` | `@google/gemini-cli` | ACP catalog |
| `qwen` | `@qwen-code/qwen-code` | ACP catalog |
| `kimi` | `@moonshot-ai/kimi-code` | ACP catalog |
| `kilo` | `@kilocode/cli` | ACP catalog |
| `cline` | `cline` | ACP catalog |
| `auggie` | `@augmentcode/auggie` | ACP catalog |
| `amp` | `@ampcode/cli` | ACP catalog |
| `autohand` | `autohand-cli` | ACP catalog |
| `codebuddy` | `@tencent-ai/codebuddy-code` | ACP catalog |
| `minimax` | `@minimax-ai/code` | ACP catalog |

Paseo lists an installed provider by itself. ACP catalog agents are added under
**Settings → Host → Providers → + Provider**. Paseo's other agents have their
own installers. Run them from the Console; they install into your home folder,
which is the Data folder, so they survive updates:

- Cursor: `curl https://cursor.com/install -fsS | bash`, then `agent login`.
- Antigravity, fx, Hoplite and Muse Code: follow the vendor's instructions,
  linked from Paseo's
  [supported providers](https://paseo.sh/docs/supported-providers).

## Docker and VM access

Fill in the **Docker socket** path to let agents run `docker`, for example to
start a database for the project they are working on or a sandbox container of
their own. Fill in the **libvirt socket** path to let them start and manage VMs
with `virsh`.

Either socket gives the agents root-level control of the whole server: anything
that can start a container or define a VM can mount your shares, read every
other app's data, or stop other containers and VMs. Only map them when you trust
every agent and prompt that runs in this container. Containers the agents start
are not limited by this container's memory settings, so give them `--memory`
caps yourself.

## Tailscale

The template is set up for Unraid's **Use Tailscale** switch (Unraid 7 or later):
the hostname defaults to `paseo` and Tailscale's state lives in the Data folder.
Turn it on, apply, and approve the container from the link in its log. Unraid
also turns on **Tailscale Serve** for the WebUI port, which gives the container
an HTTPS address such as `https://paseo.your-tailnet.ts.net` (enable MagicDNS
and HTTPS for your tailnet first). The default **Hostnames** value, `.ts.net`,
lets Paseo answer to it. Add that name as a direct connection in the phone app,
with port 443 and **Use SSL** on.

If the Unraid server itself runs Tailscale, the container can reach your other
tailnet machines by their `.ts.net` names without the switch. At startup it looks
for Tailscale's DNS at `100.100.100.100` and, if it answers, asks it first. On a
custom Docker network the container keeps Docker's own DNS, so `.ts.net` names do
not resolve there.

## Updating

Unraid shows an update on the Docker tab when a new image is out, which happens
when a pull request bumping Paseo's version is merged here. Don't update Paseo
from inside the container: it always starts the image's own version.

To stay on one version, change the Repository field to a version tag such as
`originalbyteme/unraid-paseo:0.20.1`. Going back to an older version than you
have run may not work, because newer versions migrate the database.

Updating or restarting the container interrupts running agents and terminals.
Agents, projects and worktrees stay in the Data folder.

## Building it yourself

```sh
docker build --build-context common=common -t unraid-paseo paseo
```

Every push that touches Paseo runs `.github/workflows/paseo-build.yml`, which
builds this image and the relay's and checks that this one honours PUID and
PGID, can use a mapped Docker socket, installs agents by name (omp running on
Bun) and drops settings left empty. It then starts the relay and a daemon
pointed at it, and checks that the daemon generates a password, rejects
requests without it and accepts the right one, serves the web UI, answers only
the allowed host names, keeps its password and projects across a restart,
registers with the relay and puts the relay's public address
in its pairing link, clones a repository into `/projects` and adds it to Paseo
once across restarts, gives the account zsh with Oh My Zsh, and walks through the
Console's first-open sign-in once. A password set in the environment is checked
separately.

The Paseo version is pinned in the Dockerfile and installed from npm; the build
then runs `npm audit signatures`, which checks every installed package against
npm's registry signatures and build attestations, since Paseo publishes no
checksum file. Every 6 hours `.github/workflows/paseo-bump.yml` checks Paseo's
stable releases and, when there is a newer one on npm, opens a pull request that
bumps the pin and runs the build against it. Merging that pull request publishes
the image to Docker Hub as `originalbyteme/unraid-paseo`, where Community Apps
reads its Last Update date; closing it skips that version. The same workflow
does this for the relay. A manual run of `paseo-build.yml` with **publish**
ticked republishes both pinned versions, for example after a Dockerfile change.

## Credits

Paseo is made by [Mohamed Boudra](https://github.com/getpaseo/paseo) and is
Apache License 2.0 licensed; the icon is Paseo's app icon
(`assets/brand/app-icons/paseo-lit.png` from v0.20.1), Copyright (c) 2025-present
Mohamed Boudra, used under
[Paseo's Apache License 2.0](https://github.com/getpaseo/paseo/blob/main/LICENSE).
This repository is MIT licensed.
