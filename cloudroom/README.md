# unraid-cloudroom

An unofficial Unraid template and Docker image for
[Cloudroom](https://www.cloudroom.dev)
([source](https://github.com/davidondrej/cloudroom)), which runs coding agents
such as Claude Code, Codex, Pi and OpenCode as cloud threads that you follow
from the Cloudroom desktop app. The container runs Cloudroom core, the Rust HTTP
API behind those threads, so the agents, their sessions and the saved history
live on your server while the Cloudroom app connects to it. This project is not
affiliated with Cloudroom.

The image is built from the Cloudroom source at the release's own commit and is
rebuilt whenever Cloudroom publishes a core release.

## What this image adds to Cloudroom core

- Runs core as Unraid's usual 99:100 account, with core's container mode, which
  needs no systemd, cgroups or capabilities.
- Generates the API token on the first start and keeps it in the Data folder, or
  uses one you set. The Console walks you through the GitHub and agent sign-ins
  on first use and says where to find the token.
- Installs agent CLIs by name, for example `claude codex`, into the Data folder
  so they survive updates, and sets them up so core offers them.
- Clones a list of GitHub repositories into the Projects folder.
- Offers bash, zsh with optional Oh My Zsh, or fish for the console, plus tmux.
- Works with Unraid's **Use Tailscale** switch, which gives the API the HTTPS
  address the Cloudroom app prefers.
- Can hand the agents the Docker or libvirt socket, so they can run their own
  containers and VMs.
- Ships Node, Bun, git, `gh`, ssh and rsync next to the agents, and sets up
  `room-cli`, the command Cloudroom's agents use to start child threads, share
  web previews and ask you for secrets.

## Getting started

1. **Install the template.** Until it is in Community Apps, copy it onto the
   flash drive from the Unraid terminal:

   ```sh
   curl -fsSL -o /boot/config/plugins/dockerMan/templates-user/my-Cloudroom.xml \
     https://raw.githubusercontent.com/OriginalByteMe/originalbyteme-unraid-apps/main/templates/cloudroom.xml
   ```

   Then on the Docker tab choose **Add Container** and pick **Cloudroom** from
   the user templates.
2. **Point Data and Projects at one filesystem.** The defaults are two folders
   inside one appdata share, which works. Core's disk protection refuses to run
   when they are on different filesystems, and the container then stops with an
   error that says so. See [Disk space](#disk-space).
3. **Pick your agents**, for example `claude` under **Agents**. For Codex, add
   `codex` there and fill in **Codex model**, since core has no default model
   for it. Optionally list repositories under **Repositories**, and fill in
   **GitHub token** if any are private.
4. **Apply.** Open the container's **Console**. The first time, it walks you
   through the sign-ins: GitHub with a one-time code (which also sets your git
   name and email and clones private repositories), then each installed agent
   CLI. It ends by saying where the token is; run `cat ~/.cloudroom/token` for
   the generated one. Run `onboard` to go through it again.
5. **Connect the app.** In the
   [Cloudroom app](https://github.com/davidondrej/cloudroom/releases/latest),
   open **Settings → Cloudroom account → Connect your own Core** (first-run
   setup offers **Use my own Core** at the top right), enter this server's
   address and the token. No Cloudroom account is needed. Threads you start
   there run in this container. See [Connecting](#connecting) for the address.
6. **Sign in to each agent once.** From the app, for example **Connect Claude**,
   or in the Console, which offers each installed agent's login the first time
   (`claude auth login`, `codex login --device-auth`). Logins are kept in the
   Data folder, so updates don't log you out.

## Connecting

Core serves plain HTTP on port 9840 and has no web page: the **WebUI** button
and any request without the token answer `{"error":"unauthorized"}`. Every
request needs the token, including health checks. The app connects with the
token and one of these addresses:

- **Tailscale (recommended).** Turn on Unraid's **Use Tailscale** switch, apply
  and approve the container from the link in its log. Unraid also turns on
  **Tailscale Serve** for the WebUI port, which gives the container an HTTPS
  address such as `https://cloudroom.your-tailnet.ts.net` (enable MagicDNS and
  HTTPS for your tailnet first). Only your tailnet can reach it, and every
  request still needs the token. Never use Tailscale Funnel for it: that opens
  the API to the whole internet.
- **Your LAN.** `http://<server>:9840`. Cloudroom's own setup guide asks for an
  HTTPS address and says never to send the token over public HTTP, so keep port
  9840 off the internet; whether the app accepts a plain `http://` address
  depends on its version.

If the Unraid server itself runs Tailscale, the container can reach your other
tailnet machines by their `.ts.net` names without the switch. At startup it
looks for Tailscale's DNS at `100.100.100.100` and, if it answers, asks it first.
On a custom Docker network the container keeps Docker's own DNS, so `.ts.net`
names do not resolve there.

To use your own token instead of the generated one, fill in **Token** (at least
32 visible characters). To get a new generated token, clear **Token** and delete
`.cloudroom/token` in the Data folder; the next start creates one. Apps already
connected then need the new token.

## Tips

- **Restart after installing an agent by hand.** Core looks for agent CLIs when
  it starts. Agents named under **Agents** are installed before it starts, and
  their home folders are created, so they are offered at once.
- **Codex and Pi need their settings.** Core has no default model for them: fill
  in **Codex model**, or **Pi provider** and **Pi model**. Without them the log
  says the agent is installed but not offered.
- **Use `owner/name` or HTTPS URLs with a GitHub token.** The token is set up for
  git and `gh`, and also handed to the agents' sessions, so they can push and open
  pull requests. SSH URLs need a key in `~/.ssh` (in the Data folder) and
  github.com in `known_hosts`; running `ssh -T git@github.com` once from the
  Console adds it.
- **Cloned repositories are in `/code`**, which sessions started in the Projects
  root (`"workspace":"root"` in the API) see. Cloudroom itself starts each new
  project in a fresh folder under `/code`.
- **Set Git user name and email** in the advanced view, so the agents' commits
  carry your name.
- **Keep Data and Projects on a fast pool.** Worktrees, `node_modules` and agent
  logs are lots of small files, which a cache pool or SSD handles far better
  than the parity array.
- **Cap its memory** by adding `--memory=8g` to **Extra Parameters**, so one
  runaway build can't starve the rest of the server.
- **Turn off key expiry** for the `cloudroom` machine in the Tailscale admin
  console, or it drops off your tailnet after 180 days.

## Settings

| Setting | Variable | What it does |
|---|---|---|
| Cloudroom port | 9840 | Port the Cloudroom apps connect to |
| Data | `/home/cloudroom` | Saved history (`.cloudroom/history`), the generated token, agent logins and shell settings |
| Projects | `/code` | Where Cloudroom creates its cloud folders. Must be on the Data folder's filesystem |
| Token | `CLOUDROOM_TOKEN` | The API token. Empty generates one on the first start |
| GitHub token | `GH_TOKEN` | Used by git and `gh` for clones, pushes and pull requests, and handed to the agents' sessions |
| Repositories | `GIT_REPOS` | Space-separated `owner/name` or clone URLs, cloned once into `/code` |
| Agents | `AGENTS` | Agent CLIs installed once into the Data folder; they update themselves from there. See the list below |
| Codex model | `CLOUDROOM_CODEX_MODEL` | A model your Codex account supports. Core offers Codex only with it |
| Default agent | `CLOUDROOM_HARNESS` | The agent a session uses when the app doesn't name one: `claude-code`, `codex`, `pi`, `opencode`, `openclaw` or `cursor` |
| Shell | `SHELL` | `bash`, `zsh` or `fish` for the console and Cloudroom's terminals. `tmux` is installed too |
| Oh My Zsh | `OH_MY_ZSH` | `true` installs Oh My Zsh into the Data folder on the next start, keeping an existing `.zshrc` as `.zshrc.pre-oh-my-zsh` |
| Git user name / email | `GIT_USER_NAME`, `GIT_USER_EMAIL` | Identity on the agents' commits |
| Pi provider / model | `CLOUDROOM_PI_PROVIDER`, `CLOUDROOM_PI_MODEL` | What core needs to offer Pi |
| Docker socket | `/var/run/docker.sock` | Off unless you fill it in. See below |
| libvirt socket | `/var/run/libvirt/libvirt-sock` | Off unless you fill it in. See below |
| PUID / PGID | `PUID`, `PGID` | Account core and the agents run as, 99:100 by default like other Unraid apps. Not 0 |

Core reads its own `CLOUDROOM_*` environment variables too; add one with
**Add another Path, Port, Variable, Label or Device** if you need it. The image
sets the listen address, the storage policy, the state folder and the history
mode itself.

Everything runs as that unprivileged account. The Console button drops you into
its shell too; use `sh` instead of `bash` if you need root inside the container.

## Agents

**Agents** takes these names, each installed from its vendor's official npm
package; any other word is installed as an npm package of that name. Node and
Bun are both in the image, so Bun-based CLIs such as omp run too.

| Name | npm package | In Cloudroom |
|---|---|---|
| `claude` | `@anthropic-ai/claude-code` | Offered when installed |
| `codex` | `@openai/codex` | Offered with **Codex model** set |
| `opencode` | `opencode-ai` | Offered when installed |
| `openclaw` | `openclaw` | Offered when installed |
| `pi` | `@earendil-works/pi-coding-agent` | Offered with **Pi provider** and **Pi model** set |
| `gemini` | `@google/gemini-cli` | Console only |
| `omp` | `@oh-my-pi/pi-coding-agent` | Console only |

Cloudroom also runs Cursor, Hermes, Devin, Droid, Kimi Code, fx, Antigravity and
Agent Zero's bridge. They have their own installers; run them from the Console as
the `cloudroom` user, and restart the container. They install into the home
folder, which is the Data folder, so they survive updates. See Cloudroom's
[harness guide](https://github.com/davidondrej/cloudroom/blob/main/core/docs/harnesses.md)
for what each needs.

## Disk space

Core refuses to start unless its folders are on one filesystem, because it
measures free space there: it warns at 5 GB available, pauses the agents below
2 GB and resumes above 2.5 GB. The image puts `/tmp`, core's cache and its history
in the Data folder for this, which leaves two rules for you:

- Data and Projects must be on the same filesystem, for example both inside one
  appdata share. Docker mounts `/code` itself, and core won't accept a link
  there. On a different pair the container logs an error and stops.
- Don't map anything over `/tmp`.

Free space on Unraid is the share's, not the container's, so a full array pauses
the agents even though the container has no limit of its own.

## Security

Core's container mode is meant for machines where the container is the security
boundary, and that is how to read this one:

- Core and the agents run as the same account. An agent can read the token file
  (`~/.cloudroom/token`), the saved history and every other agent's login. Run
  it for one trusted user.
- The agents run without approval prompts, as in Cloudroom's own sandboxes.
- Core listens on every interface, which it allows only with
  `CLOUDROOM_ALLOW_NON_LOOPBACK_HTTP=1`, so the image sets it. The token is the
  only protection and the traffic is plain HTTP, except through Tailscale Serve.
- The image has no `sudo`. Core's container mode insists on the policy setting
  `agent_sudo`, which only turns off a no-new-privileges flag; it grants nothing
  that isn't there.
- Nothing is uploaded: without `CLOUDROOM_API_URL`, history and diagnostics stay
  in the Data folder. (The desktop app has its own telemetry setting.)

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

## What isn't here

Some of Cloudroom works only on its hosted service: GPUs, Cloud loops, computer
use, the Cloud environment settings, phone access while your computer is off, and
one isolated sandbox per thread. Here every thread shares this one container. See
Cloudroom's [self-host guide](https://github.com/davidondrej/cloudroom/blob/main/core/docs/setup.md#your-own-server-vs-cloudroom-cloud).

**There is no relay image.** Cloudroom Connect, the relay in the Cloudroom
repository (`gui/apps/connect`), reaches the desktop app's own server from a
phone at `cloudroom.run`. It is a Cloudflare Worker tied to Cloudroom's own
Cloudflare account, it checks every sign-in against cloudroom.dev's website, and it
relays the desktop app, not core. It isn't built to be self-hosted, so this
repository ships none. The `relay` endpoint on core is only where that website
delivers messages between cloud threads.

## Updating

Unraid shows an update on the Docker tab when a new image is out, which happens
when a pull request bumping Cloudroom's version is merged here. Cloudroom asks
that core and the app are upgraded together, so update the app at about the same
time.

To stay on one version, change the Repository field to a version tag such as
`originalbyteme/unraid-cloudroom:0.1.150`.

Updating or restarting the container interrupts running agents. Core saves
every session before it acts, and recovers the ones it can when it starts; see
Cloudroom's
[session lifecycle](https://github.com/davidondrej/cloudroom/blob/main/core/docs/session-lifecycle.md).
To back up the history, stop the container and copy `.cloudroom/history` from the
Data folder.

## Building it yourself

```sh
docker build -t unraid-cloudroom cloudroom
```

The build compiles core with `cargo build --locked --release`, which takes a few
minutes. Every push that touches Cloudroom runs
`.github/workflows/cloudroom-build.yml`, which builds the image and checks that
it honours PUID and PGID, can use a mapped Docker socket, installs agents by name
(omp running on Bun), and reports the pinned version. It also starts the server
twice, with a generated token and with one you set, and checks that requests
without the token get a 401 and requests with it are answered, that the generated
token survives a restart and isn't logged, that the installed agent is offered,
and that a repository is cloned into `/code`.

The Cloudroom version and the commit it points to are pinned in the Dockerfile.
Every 6 hours `.github/workflows/cloudroom-bump.yml` checks Cloudroom's core
releases and, when there is a newer one, opens a pull request that bumps the pin
and runs the build against it. Merging that pull request publishes the image to
Docker Hub as `originalbyteme/unraid-cloudroom`, where Community Apps reads its
Last Update date; closing it skips that version. A manual run of
`cloudroom-build.yml` with **publish** ticked republishes the pinned version, for
example after a Dockerfile change.

## Credits

Cloudroom is open source at [davidondrej/cloudroom](https://github.com/davidondrej/cloudroom)
under the Apache License 2.0; the icon is Cloudroom's logo
(`gui/assets/room-logo.png` in that repository), used under that license. This
repository is MIT licensed.
