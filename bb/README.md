# unraid-bb

An unofficial Unraid template and Docker image for
[bb](https://getbb.app) ([source](https://github.com/get-bb/bb)), the agentic
IDE for coding agents such as Claude Code, Codex, Pi, OpenCode, Grok Build and
Hermes, also described as an Agent Development Environment. The container runs
`bb-app`, which starts bb's server, host daemon and web app together, so the
agents, projects, worktrees and terminals live on your server while you open bb
in a browser, the desktop app or the phone app. This project is not affiliated
with bb or its maker.

## Read this first: bb has no sign-in

bb 0.51, the release this image is built on, has no sign-in on its HTTP port.
bb's own [security policy](https://github.com/get-bb/bb/blob/main/SECURITY.md)
says so: its local HTTP API is "unauthenticated by design: anyone who can reach
it can run commands on the host". bb listens on `127.0.0.1` by default; this
image has to listen on `0.0.0.0` so Unraid can publish the port.

That means anyone who can open `http://<server>:38886` can run commands as the
container's account, read every file the container can see (your Projects,
the Data folder with the agents' logins, the GitHub token) and use every agent
you have signed in. With the Docker socket mapped they also control the whole
server. So:

- **Keep the port on a network you trust**: your LAN, a VLAN, or your tailnet.
  Never forward it from your router, never put it behind a public reverse proxy
  and never turn on Tailscale Funnel for it.
- **Leave the Docker and libvirt sockets empty** unless you accept that
  everyone who can reach the port gets root-level control of the server.
- **Remote access** goes through Tailscale (your tailnet's ACLs are the
  boundary) or through bb connect (below), not through an open port.

### Sign-in, once a release has it

bb's `main` branch and its nightly builds have an opt-in **Require sign-in**
(Settings → Devices, `bb access`): every browser, phone or CLI other than the
server machine enters a one-time pairing code, which lasts 10 minutes. It is
not in 0.51.0; the image checks, with `bb access --help`, whether the release
it is built on has it. When one does:

- The first start turns it on before bb listens on the network. bb only changes
  that setting through a running server, so the entrypoint runs one on the
  container's own loopback address, switches sign-in on and stops it again. If
  that fails, the container stops with an error instead of starting open.
- Run `bb access pair` in the Console for a code, open the WebUI and enter it.
  The Console's first-open walkthrough, and `onboard`, offer to make one.
- What you choose afterwards in **Settings → Devices** stays: the image does
  not switch it back on at every start. It leaves a marker in
  `~/.bb/unraid-require-sign-in` after the first time.
- **Require sign-in** (`REQUIRE_SIGN_IN`, advanced) set to `false` skips all of
  this and starts bb open, with a warning in the log.

Until then, every start logs a warning that this release has no sign-in, and
the smoke test in `bb-build.yml` checks for it, so a release that gains sign-in
is noticed when its bump pull request is built.

### Reaching bb from outside

- **Tailscale.** Turn on Unraid's **Use Tailscale** switch for this container,
  or use the Tailscale on the Unraid host. See [Tailscale](#tailscale).
- **bb connect.** `bb account login` in the Console prints a getbb.app link and
  a code to approve; after that bb is reachable at
  `https://<handle>.getbb.app`, through a tunnel the container opens outward,
  and only for your bb account. It is run by bb's maker, not by this image, and
  its server is not something you can host yourself: `bb connect` and
  `bb account login` accept only getbb.app. There is therefore no relay image
  here.
- **The phone app.** Over bb connect it pairs with an account. Its Direct mode
  takes any `http(s)://` address the phone can reach and is, in bb's words,
  unauthenticated, the same trust model as a browser on a LAN.

## What this image adds to bb

- Starts `bb-app` as Unraid's usual 99:100 account, bound to `0.0.0.0` on
  port 38886, with bb's in-app updater off so the container always runs the
  image's version.
- Installs agent CLIs by name, for example `claude codex`, into the Data folder
  so they survive updates.
- Clones a list of GitHub repositories into a Projects folder and adds them to
  bb as projects.
- Offers bash, zsh with optional Oh My Zsh, or fish for the terminals, plus tmux.
- Works with Unraid's **Use Tailscale** switch.
- Can hand the agents the Docker or libvirt socket, so they can run their own
  containers and VMs.
- Ships rsync next to git and ssh, so agents can copy files to and from other
  machines.
- Turns on bb's Require sign-in at the first start for releases that have it.

## Getting started

1. **Install the template.** Until it is in Community Apps, copy it onto the
   flash drive from the Unraid terminal:

   ```sh
   curl -fsSL -o /boot/config/plugins/dockerMan/templates-user/my-bb.xml \
     https://raw.githubusercontent.com/OriginalByteMe/originalbyteme-unraid-apps/main/templates/bb.xml
   ```

   Then on the Docker tab choose **Add Container** and pick **bb** from the
   user templates.
2. **Point Projects at your code.** The default is a folder inside appdata; any
   share works.
3. **List your repositories.** Put them under **Repositories** as `owner/name`,
   and fill in **GitHub token** if any are private. They are cloned and added to
   bb on the first start, so your projects are waiting when you open it.
4. **Pick your agents and shell**, for example `claude codex` under **Agents**,
   and `zsh` with **Oh My Zsh** set to `true`.
5. **Apply and open.** Click the container's **WebUI**
   (`http://<server>:38886`). Open it by IP address, or fill in **App URL** if
   you use a name; see [Names and App URL](#names-and-app-url). bb walks you
   through its first-run setup.
6. **Sign in on first use of the Console.** The first time you open it, it walks
   you through GitHub (a one-time code at `https://github.com/login/device`,
   which also sets your git name and email and clones private repositories),
   each installed agent CLI (`claude auth login`, `codex login --device-auth`),
   and, on releases with sign-in, a pairing code for your first device. Logins
   are kept in the Data folder, so updates don't log you out. Run `onboard` to
   go through it again. Agents such as omp sign in from their own `/login`. bb
   picks up the credentials the agent CLIs already have.

## Names and App URL

bb only answers requests for `localhost`, an IP address, or the one name in
**App URL** (`BB_APP_URL`); any other `Host` gets `403 forbidden_host`. So
`http://192.168.1.10:38886` works as it is, while `http://tower:38886` needs
**App URL** set to `http://tower:38886`. Tailscale Serve's HTTPS address needs
the same: set **App URL** to `https://bb.your-tailnet.ts.net`. It holds one
address; use the IP address for anything else. Leave it empty to use IP
addresses only.

## Tips

- **Get your repositories in early.** Fill in **Repositories** before the first
  start. Adding one later and applying clones only the new one; existing clones
  are never touched or deleted. You can also `git clone` into `/projects` from
  the Console and add it in bb.
- **Use `owner/name` or HTTPS URLs with a GitHub token.** The token is set up
  for both git and `gh`, so agents can push and open pull requests. SSH URLs
  need a key in `~/.ssh` (in the Data folder) and github.com in `known_hosts`;
  running `ssh -T git@github.com` once from the Console adds it.
- **Set Git user name and email** in the advanced view, so the agents' commits
  carry your name.
- **Keep Data and Projects on a fast pool.** Worktrees, `node_modules`, agent
  logs and bb's SQLite database are lots of small files, which a cache pool or
  SSD handles far better than the parity array.
- **Cap its memory** by adding `--memory=8g` to **Extra Parameters**, so one
  runaway build can't starve the rest of the server.
- **Turn off key expiry** for the `bb` machine in the Tailscale admin console,
  or it drops off your tailnet after 180 days.
- **Telemetry.** bb sends anonymous usage telemetry by default (app starts,
  thread and message counts, plugin installs; no content). Set **Telemetry** to
  `false` to turn it off.
- **Other bb settings.** bb reads its own `BB_*` environment variables, listed
  in its [configuration docs](https://github.com/get-bb/bb/blob/main/docs/configuration.md);
  add one with **Add another Path, Port, Variable, Label or Device**. Give it a
  value: bb stops at start-up on an empty `BB_TELEMETRY`, which is why the image
  clears **App URL** and **Telemetry** when they are empty.

## Settings

| Setting | Variable | What it does |
|---|---|---|
| bb port | 38886 | Port the web UI and the apps connect to |
| Data | `/home/bb` | bb's database (`.bb`), threads, settings, worktrees, agent logins and shell settings |
| Projects | `/projects` | Your repositories. Add projects from here in bb; point it at any share |
| App URL | `BB_APP_URL` | The one name, besides IP addresses and localhost, bb answers to. See [Names and App URL](#names-and-app-url) |
| GitHub token | `GH_TOKEN` | Used by git and `gh` for clones, pushes and pull requests |
| Repositories | `GIT_REPOS` | Space-separated `owner/name` or clone URLs, cloned once into `/projects` and added to bb |
| Agents | `AGENTS` | Agent CLIs installed once into the Data folder; they update themselves from there. See the list below |
| Shell | `SHELL` | `bash`, `zsh` or `fish` for bb's terminals and the console. `tmux` is installed too |
| Oh My Zsh | `OH_MY_ZSH` | `true` installs Oh My Zsh into the Data folder on the next start, keeping an existing `.zshrc` as `.zshrc.pre-oh-my-zsh` |
| Git user name / email | `GIT_USER_NAME`, `GIT_USER_EMAIL` | Identity on the agents' commits |
| Require sign-in | `REQUIRE_SIGN_IN` | `true` by default. Turns bb's sign-in on at the first start on releases that have it; `false` leaves bb open. No effect on 0.51 |
| Telemetry | `BB_TELEMETRY` | `false` turns bb's anonymous usage telemetry off. Empty keeps bb's default |
| Docker socket | `/var/run/docker.sock` | Off unless you fill it in. See below |
| libvirt socket | `/var/run/libvirt/libvirt-sock` | Off unless you fill it in. See below |
| PUID / PGID | `PUID`, `PGID` | Account the agents run as, 99:100 by default like other Unraid apps |

The agents run as that unprivileged account. The Console button drops you into
its shell too, with the `bb` command on the path; use `sh` instead of `bash` if
you need root inside the container.

## Agents

**Agents** takes these names, each installed from its vendor's official npm
package; any other word is installed as an npm package of that name. Node and
Bun are both in the image, so Bun-based CLIs such as omp run too.

| Name | npm package | In bb |
|---|---|---|
| `claude` | `@anthropic-ai/claude-code` | Claude Code provider |
| `codex` | `@openai/codex` | Codex provider |
| `pi` | `@earendil-works/pi-coding-agent` | Pi provider |
| `opencode` | `opencode-ai` | OpenCode, through ACP |
| `omp` | `@oh-my-pi/pi-coding-agent` | omp, through ACP |
| `gemini` | `@google/gemini-cli` | A custom ACP agent |

bb's other agents have their own installers. Run them from the Console; they
install into your home folder, which is the Data folder, so they survive
updates. bb's [provider list](https://github.com/get-bb/bb/blob/main/packages/bb-app/README.md#provider-credentials)
has each one's command: Grok Build, Hermes Agent, Antigravity and fx.

## Docker and VM access

Fill in the **Docker socket** path to let agents run `docker`, for example to
start a database for the project they are working on or a sandbox container of
their own. Fill in the **libvirt socket** path to let them start and manage VMs
with `virsh`.

Either socket gives the agents root-level control of the whole server: anything
that can start a container or define a VM can mount your shares, read every
other app's data, or stop other containers and VMs. On a bb release without
sign-in that includes everyone who can reach the port. Only map them when you
trust every agent, every prompt and every device on the network that runs or
reaches this container. Containers the agents start are not limited by this
container's memory settings, so give them `--memory` caps yourself.

## Tailscale

The template is set up for Unraid's **Use Tailscale** switch (Unraid 7 or later):
the hostname defaults to `bb` and Tailscale's state lives in the Data folder.
Turn it on, apply, and approve the container from the link in its log. Unraid
also turns on **Tailscale Serve** for the WebUI port, which gives the container
an HTTPS address such as `https://bb.your-tailnet.ts.net` (enable MagicDNS and
HTTPS for your tailnet first). Set **App URL** to that address, or bb refuses
the name. Your tailnet's ACLs are then the only thing between a device and bb
on a release without sign-in, so keep them tight, and do not turn on Funnel.

If the Unraid server itself runs Tailscale, the container can reach your other
tailnet machines by their `.ts.net` names without the switch, for example to
add them as machines in bb. At startup it looks for Tailscale's DNS at
`100.100.100.100` and, if it answers, asks it first. On a custom Docker network
the container keeps Docker's own DNS, so `.ts.net` names do not resolve there.

## Updating

Unraid shows an update on the Docker tab when a new image is out, which happens
when a pull request bumping bb's version is merged here. The container runs bb
with its in-app updater off, so **Settings → Updates** in bb can't update it;
update it from the Docker tab instead.

To stay on one version, change the Repository field to a version tag such as
`originalbyteme/unraid-bb:0.51.0`. Going back to an older version than you have
run may not work, because newer versions migrate the database.

Updating or restarting the container interrupts running agents and terminals.
Threads, settings and worktrees stay in the Data folder.

## Building it yourself

```sh
docker build --build-context common=common -t unraid-bb bb
```

Every push that touches bb runs `.github/workflows/bb-build.yml`, which builds
the image and checks that it honours PUID and PGID, can use a mapped Docker
socket, installs agents by name (omp running on Bun), opens the Console as the
`bb` account with its first-open sign-in walkthrough, starts the server with a repository to clone,
adds that repository to bb as a project once across restarts, answers only the
host names it should, and gives the account zsh with Oh My Zsh. It also checks
the sign-in: on a release that has it, an unauthenticated request is refused and
a pairing code lets one through; on one without, the log must carry the
no-sign-in warning.

The bb version is pinned in the Dockerfile and installed from npm as `bb-app`.
The build checks the package's registry signatures and build provenance with
`npm audit signatures`, and that its native parts (SQLite, the terminal, the
file watcher) load. Every 6 hours `.github/workflows/bb-bump.yml` checks bb's
latest stable GitHub release and, when there is a newer one that is on npm too,
opens a pull request that bumps the pin and runs the build against it. Merging
that pull request publishes the image to Docker Hub as
`originalbyteme/unraid-bb`, where Community Apps reads its Last Update date;
closing it skips that version. A manual run of `bb-build.yml` with **publish**
ticked republishes the pinned version, for example after a Dockerfile change.

## Credits

bb is made by [the bb project](https://github.com/get-bb/bb) and is MIT
licensed, Copyright (c) 2026 Michael Yong; the icon is bb's
(`apps/app/public/icon-512-maskable.png`), used under
[bb's MIT license](https://github.com/get-bb/bb/blob/main/LICENSE). This
repository is MIT licensed.
