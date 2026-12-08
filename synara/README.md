# unraid-synara

An unofficial Unraid template and Docker image for
[Synara](https://www.trysynara.com) ([source](https://github.com/Emanuele-web04/synara)),
a workspace for coding agents such as Claude Code, Codex, Cursor and OpenCode.
The container runs Synara's headless server, so the agents, projects, worktrees
and terminals live on your server while you work from Synara's web app in any
browser. This project is not affiliated with Synara.

The image is rebuilt whenever Synara publishes a release.

## What this image adds to Synara

- Starts Synara's headless server as Unraid's usual 99:100 account;
  `synara-pair` in the Console prints the one-time link that signs a browser in.
- Walks you through the sign-ins the first time you open the Console: GitHub
  and the agents by one-time code, and the pairing link. Logins stay in the Data
  folder.
- Installs agent CLIs by name, for example `claude codex`, into the Data folder
  so they survive updates.
- Clones a list of GitHub repositories into a Projects folder you choose.
- Offers bash, zsh with optional Oh My Zsh, or fish for the terminals, plus tmux.
- Works with Unraid's **Use Tailscale** switch, so any device on your tailnet can
  connect, over HTTPS too.
- Can hand the agents the Docker or libvirt socket, so they can run their own
  containers and VMs.
- Ships rsync next to git and ssh, so agents can copy files to and from other
  machines.

## Getting started

1. **Install the template.** Until it is in Community Apps, copy it onto the
   flash drive from the Unraid terminal:

   ```sh
   curl -fsSL -o /boot/config/plugins/dockerMan/templates-user/my-Synara.xml \
     https://raw.githubusercontent.com/OriginalByteMe/originalbyteme-unraid-apps/main/templates/synara.xml
   ```

   Then on the Docker tab choose **Add Container** and pick **Synara** from the
   user templates.
2. **Point Projects at your code.** The default is a folder inside appdata; any
   share works.
3. **List your repositories.** Put them under **Repositories** as `owner/name`,
   and fill in **GitHub token** if any are private. They are cloned into the
   Projects folder on the first start.
4. **Pick your agents and shell**, for example `claude codex` under **Agents**,
   and `zsh` with **Oh My Zsh** set to `true`.
5. **Apply and pair.** Open the container's **Console**. The first time, it walks
   you through the sign-ins and shows the pairing link; later, run `synara-pair`
   for the current one. It prints a link such as `http://localhost:3773/pair#token=…`. Open it on the
   device you are pairing, with your server's address and the port you chose
   (`3774` by default) in place of `localhost:3773`. That browser is signed in.
   See [Pairing](#pairing) for what the link does and when it runs out.
6. **Add your projects.** In Synara, add each repository from the Projects
   folder, which is `/projects` in the container.
7. **Log in to each agent once.** The Console's first-open walkthrough offers
   each installed agent's login; or run, for example, `claude` and then
   `/login`, or `codex login --device-auth`. Logins are kept in the Data folder,
   so updates don't log you out. Run `onboard` to go through the sign-ins again.

## Pairing

Synara signs a browser in with a one-time link, which it prints when the server
starts: `/pair#token=…` on the server's address. The link works once, expires
after 5 minutes and makes the browser an owner of the server for 30 days.
The server prints one link per start and has no command for another, so a new
link means restarting the container. `synara-pair` reads the current one from the
server's log in the Data folder and tells you how long it has left. It is also in
the container's log on the Docker tab.

The link says `localhost:3773` because that is the address the server sees
inside the container. Swap in the address and port you reach Synara at.

**The Auth token setting is not a login.** Synara won't listen beyond localhost
without a token, and the token turns sign-in on; nothing accepts it as a
password. Leave it empty and the container makes one on the first start and keeps
it in the Data folder, in `.synara/unraid/auth-token`.

**Plain HTTP needs a decision.** Synara refuses to serve unencrypted traffic
beyond localhost unless you accept that. **Allow insecure remote** is `true` in
the template, which suits `http://server:3774` on your own network. To serve
Synara over HTTPS, put it behind a reverse proxy or Tailscale Serve (see
[Tailscale](#tailscale)), fill in **Public URL** with that address, and set
**Allow insecure remote** to `false`. Synara then sets secure cookies, so use the
HTTPS address: the browser won't send them back over plain HTTP.

## Tips

- **Get your repositories in early.** Fill in **Repositories** before the first
  start. Adding one later and applying clones only the new one; existing clones
  are never touched or deleted. You can also `git clone` into `/projects` from
  the Console.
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
- **Turn off key expiry** for the `synara` machine in the Tailscale admin
  console, or it drops off your tailnet after 180 days.

## Settings

| Setting | Variable | What it does |
|---|---|---|
| Synara port | 3774 → 3773 | Host port 3774 maps to container port 3773, where Synara listens. 3774 by default so it doesn't clash with T3 Code on 3773; change only the host port |
| Data | `/home/synara` | Threads, settings, paired browsers, worktrees, agent logins and shell settings |
| Projects | `/projects` | Your repositories. Add projects from here in Synara; point it at any share |
| Allow insecure remote | `SYNARA_ALLOW_INSECURE_REMOTE` | `true` serves plain HTTP beyond localhost. `false` needs Public URL |
| Public URL | `SYNARA_PUBLIC_URL` | The HTTPS address Synara is reached at behind a reverse proxy or Tailscale Serve, with no path |
| GitHub token | `GH_TOKEN` | Used by git and `gh` for clones, pushes and pull requests |
| Repositories | `GIT_REPOS` | Space-separated `owner/name` or clone URLs, cloned once into `/projects` |
| Agents | `AGENTS` | Agent CLIs installed once into the Data folder; they update themselves from there. See the list below |
| Shell | `SHELL` | `bash`, `zsh` or `fish` for Synara's terminals and the console. `tmux` is installed too |
| Oh My Zsh | `OH_MY_ZSH` | `true` installs Oh My Zsh into the Data folder on the next start, keeping an existing `.zshrc` as `.zshrc.pre-oh-my-zsh` |
| Auth token | `SYNARA_AUTH_TOKEN` | Switches sign-in on; empty generates one. Not a login, see [Pairing](#pairing) |
| Git user name / email | `GIT_USER_NAME`, `GIT_USER_EMAIL` | Identity on the agents' commits |
| Docker socket | `/var/run/docker.sock` | Off unless you fill it in. See below |
| libvirt socket | `/var/run/libvirt/libvirt-sock` | Off unless you fill it in. See below |
| PUID / PGID | `PUID`, `PGID` | Account the agents run as, 99:100 by default like other Unraid apps |

Synara reads its own `SYNARA_*` environment variables too, for example
`SYNARA_MAX_IDLE_PROVIDER_RUNTIMES`; add one with **Add another Path, Port,
Variable, Label or Device** if you need it. The server's data lives in
`.synara` inside the Data folder, and the `synara` command in the Console reads
the same folder.

The agents run as that unprivileged account. The Console button drops you into
its shell too; use `sh` instead of `bash` if you need root inside the container.

## Agents

**Agents** takes these names, each installed from its vendor's official npm
package; any other word is installed as an npm package of that name. Node and
Bun are both in the image, so Bun-based CLIs such as omp run too.

| Name | npm package | In Synara |
|---|---|---|
| `claude` | `@anthropic-ai/claude-code` | Claude Code |
| `codex` | `@openai/codex` | Codex |
| `opencode` | `opencode-ai` | OpenCode |
| `pi` | `@earendil-works/pi-coding-agent` | Pi |
| `omp` | `@oh-my-pi/pi-coding-agent` | Oh My Pi |

OpenCode's newer V2 line is `@opencode/cli`; give that as the name to install it
instead. Synara's other providers have their own installers. Run them from the
Console; they install into your home folder, which is the Data folder, so they
survive updates:

- Cursor: `curl https://cursor.com/install -fsS | bash`
- Antigravity: `curl -fsSL https://antigravity.google/cli/install.sh | bash`
- Grok Build: `curl -fsSL https://x.ai/cli/install.sh | bash`
- Factory Droid: `curl -fsSL https://app.factory.ai/cli | sh`
- Devin: `curl -fsSL https://cli.devin.ai/install.sh | bash`

These commands come from Synara's
[provider guides](https://www.trysynara.com/docs/providers); the image doesn't
test them.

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
the hostname defaults to `synara` and Tailscale's state lives in the Data folder.
Turn it on, apply, and approve the container from the link in its log. Unraid
also turns on **Tailscale Serve** for the WebUI port, which gives the container
an HTTPS address such as `https://synara.your-tailnet.ts.net` (enable MagicDNS
and HTTPS for your tailnet first). Put that address in **Public URL**, set
**Allow insecure remote** to `false`, apply, and pair with `synara-pair` as
above.

If the Unraid server itself runs Tailscale, the container can reach your other
tailnet machines by their `.ts.net` names without the switch. At startup it
looks for Tailscale's DNS at `100.100.100.100` and, if it answers, asks it
first. On a custom Docker network the container keeps Docker's own DNS, so
`.ts.net` names do not resolve there.

## Synara's phone app and remote connections

Synara's iPhone app and its connections between computers use Synara's managed
remote access: you sign in with a Synara account, and
[trysynara.com/remote](https://www.trysynara.com/remote) lists it under the
paid Synara Alto plan. Upstream's
[managed-remote notes](https://github.com/Emanuele-web04/synara/blob/main/docs/cloudflare-remote.md)
say it needs no Synara relay but runs through Cloudflare tunnels set up by
Synara's account service, so there is no relay to host here and this image
doesn't configure it. Everything above uses the web app over your LAN or
Tailscale. Synara's `synara auth --device-code` links a headless server to an
account; this image doesn't test that.

## Updating

Unraid shows an update on the Docker tab when a new image is out, which happens
when a pull request bumping Synara's version is merged here. The web app is
served by the same server, so it always matches.

To stay on one version, change the Repository field to a version tag such as
`originalbyteme/unraid-synara:1.8.1`. Going back to an older version than you
have run may not work, because newer versions migrate the database; Synara's
[headless guide](https://www.trysynara.com/docs/workflows/headless-server) says
to back up the data directory before updating.

Updating or restarting the container interrupts running agents and terminals.
Threads, settings and worktrees stay in the Data folder, and a restart prints a
new pairing link; browsers that are already paired stay signed in.

## Building it yourself

```sh
docker build -t unraid-synara synara
```

Every push that touches Synara runs `.github/workflows/synara-build.yml`, which
builds the image and checks that it honours PUID and PGID, can use a mapped
Docker socket, installs agents by name (omp running on Bun), loads Synara's
dependencies and runs a command in a terminal, and refuses plain HTTP unless it
is allowed. It then starts the server, checks that unauthenticated requests are
rejected, pairs a browser with `synara-pair`, checks that the link works once and
that the Auth token is no login, clones a repository, gives the account zsh with
Oh My Zsh, and checks that the paired session and the token survive a restart and
re-creating the container.

The Synara version is pinned in the Dockerfile together with the SHA-256 GitHub
records for the release's server tarball; Synara publishes no checksum file. To
build another version, pass both as `--build-arg SYNARA_VERSION=…` and
`--build-arg SYNARA_SHA256=…`. Every 6 hours `.github/workflows/synara-bump.yml`
checks Synara's stable releases and, when there is a newer one, opens a pull
request that bumps both pins and runs the build against it. Merging that pull
request publishes the image to Docker Hub as `originalbyteme/unraid-synara`,
where Community Apps reads its Last Update date; closing it skips that version. A
manual run of `synara-build.yml` with **publish** ticked republishes the pinned
version, for example after a Dockerfile change.

## Credits

Synara is made by [Emanuele Di Pietro and T3 Tools](https://github.com/Emanuele-web04/synara)
and is MIT licensed; the icon is Synara's `assets/prod/black-universal-1024.png`,
Copyright (c) 2026 T3 Tools Inc. and Emanuele Di Pietro, used under
[Synara's MIT license](https://github.com/Emanuele-web04/synara/blob/main/LICENSE).
This repository is MIT licensed.
