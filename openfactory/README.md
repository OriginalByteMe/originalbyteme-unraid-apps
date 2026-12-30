# unraid-openfactory

An unofficial Unraid template and Docker image for
[OpenFactory](https://openfactory.agently.dev)
([source](https://github.com/AgentlyLabs/OpenFactory)), a terminal app that puts
your AI plans on one screen and has one coding agent build, another review, and
you decide what gets merged. This project is not affiliated with Agently.

OpenFactory has no web page. You use it from the container's Console, or from any
machine that can SSH to your server:

```sh
ssh -t root@<server> docker exec -it OpenFactory bash
```

## What this image adds to OpenFactory

- Its workers (`openfactory start builder`) go on when you close the Console,
  and start again with the container. One you stopped stays stopped.
- Runs as Unraid's usual 99:100 account.
- Installs agent CLIs by name, for example `claude codex`, into the Data folder
  so they survive updates.
- Walks you through signing in to GitHub and the agents the first time you open
  the Console. Logins stay in the Data folder.
- Clones a list of GitHub repositories into a Projects folder.
- Offers bash, zsh or fish, plus tmux.
- Works with Unraid's **Use Tailscale** switch.
- Can hand the agents the Docker or libvirt socket, so they can run their own
  containers and VMs.

## Getting started

1. **Install the template.** Until it is in Community Apps, copy it onto the
   flash drive from the Unraid terminal:

   ```sh
   curl -fsSL -o /boot/config/plugins/dockerMan/templates-user/my-OpenFactory.xml \
     https://raw.githubusercontent.com/OriginalByteMe/originalbyteme-unraid-apps/main/templates/openfactory.xml
   ```

   Then on the Docker tab choose **Add Container** and pick **OpenFactory** from
   the user templates.
2. **Pick your projects, agents and shell**, then **Apply**.
3. **Open the Console** and sign in to GitHub and the agents. Run `onboard` to
   go through it again.
4. **Set up a project.** Run `openfactory` in `/projects/<repo>`, and follow
   [its guide](https://github.com/AgentlyLabs/OpenFactory#start-here). Commit
   the files it adds, since the agents work from the last commit.
5. **Hand it a list, and leave:**

   ```sh
   openfactory task "Refuse an empty note" --workflow bug
   openfactory start builder --with claude
   openfactory start reviewer --with codex
   ```

   `openfactory agents` shows the workers and `openfactory needs` what waits for you.

## Updates

The image is rebuilt for each OpenFactory release on GitHub, which npm can trail
by several versions. Update the container rather than running
`openfactory update`. A step that is running when the container stops is done
again from the last handover.

## Credits

The icon is from [OpenFactory's website](https://openfactory.agently.dev), and
OpenFactory is MIT licensed.
