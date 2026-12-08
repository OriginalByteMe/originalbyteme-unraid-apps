# unraid-paseo-relay

An unofficial Unraid template and Docker image for the self-hosted
[Paseo relay](https://github.com/getpaseo/paseo-relay), the service Paseo
([paseo.sh](https://paseo.sh)) apps use to reach a daemon they cannot connect to
directly, such as a phone away from home. Run it next to the
[Paseo container](../paseo/README.md) and phones reach your server through a
relay you own, instead of Paseo's public one at `relay.paseo.sh`. This project is
not affiliated with Paseo.

The traffic is end-to-end encrypted between the app and the daemon, so the relay
only passes bytes along; it cannot read them. The relay has no sign-in of its
own and keeps no data. Anyone who can reach its port can use it to connect
their own Paseo daemon, and the daemon's password, which every client sends
inside the encrypted channel, is what protects your server.

## What this image is

The image is built from source at a pinned commit of
[getpaseo/paseo-relay](https://github.com/getpaseo/paseo-relay) (Apache
License 2.0), the way its own Dockerfile builds it, but on Ubuntu and running as
Unraid's 99:100 account. The relay publishes no releases, so a pull request bumps
the pinned commit whenever its `main` branch moves; see
[Building it yourself](#building-it-yourself). Paseo also publishes its own image,
`ghcr.io/getpaseo/paseo-relay`, which runs the same release.

The relay holds its state in memory, so it needs no folders, and restarting it
only drops the open connections; a Paseo daemon reconnects by itself. It runs a
single node; its clustering settings are left at their defaults.

## Getting started

1. **Install the template.** Until it is in Community Apps, copy it onto the
   flash drive from the Unraid terminal:

   ```sh
   curl -fsSL -o /boot/config/plugins/dockerMan/templates-user/my-Paseo-Relay.xml \
     https://raw.githubusercontent.com/OriginalByteMe/originalbyteme-unraid-apps/main/templates/paseo-relay.xml
   ```

   Then on the Docker tab choose **Add Container** and pick **Paseo-Relay** from
   the user templates.
2. **Apply**, then click **WebUI**. It opens `/health`, which answers
   `{"status":"ok"}` when the relay is running. `/ready` and `/metrics` (in
   Prometheus format) are on the same port.
3. **Point the Paseo container at it.** In its template fill in
   **Relay enabled** `true` and **Relay address** `<server>:4000`, with the
   Unraid server's address, or `Paseo-Relay:4000` if both containers are on a
   custom Docker network where container names resolve. Apply, so the daemon
   restarts.
4. **Make it reachable for your phone.** A phone away from home cannot reach
   `<server>:4000`, so give the relay a public address: forward its port on your
   router, or better, put it behind a reverse proxy with HTTPS that passes
   WebSocket upgrades through, for example at `relay.example.com:443`. Then fill
   in the Paseo container's **Relay public address** with that, and **Relay
   public address uses TLS** `true` if it is HTTPS. The hosted web app at
   app.paseo.sh needs the HTTPS form, since a page loaded over HTTPS cannot open
   a plain `ws://` connection.
5. **Pair.** Open the Paseo container's Console and run `paseo daemon pair`. It
   prints a pairing link and QR code that carry the public address. Open the link
   on the phone, or scan the code, and enter the Paseo password.

To check that the daemon found the relay, open `http://<server>:4000/metrics`:
`paseo_relay_active_sessions` is 1 for one connected daemon.

## Settings

| Setting | Variable | What it does |
|---|---|---|
| Relay port | 4000 | Port the daemon and the apps connect to |

The relay reads its own `PASEO_RELAY_*` variables, listed in its
[README](https://github.com/getpaseo/paseo-relay#runtime-contract), for example
`PASEO_RELAY_OOM_MIN_AVAILABLE_PERCENT`; add one with **Add another Path, Port,
Variable, Label or Device** if you need it. The image sets `PASEO_RELAY_HOST` to
`0.0.0.0` and `PASEO_RELAY_PORT` to `4000`; keep those and change the port in the
template. Settings left empty are dropped rather than passed on as empty values,
which the relay refuses to start with.

The container runs as the unprivileged 99:100 account and has no PUID or PGID
setting, since it writes no files. The Console opens as that account too.

## Updating

Unraid shows an update on the Docker tab when a new image is out, which happens
when a pull request bumping the relay's commit is merged here. To stay on one
build, change the Repository field to a tag such as
`originalbyteme/unraid-paseo-relay:74de39d04985`, the first 12 characters of the
commit. Restarting the container drops the open connections; the Paseo daemon
reconnects by itself.

## Building it yourself

```sh
docker build -t unraid-paseo-relay paseo-relay
```

Every push that touches Paseo or the relay runs `.github/workflows/paseo-build.yml`,
which builds this image next to the Paseo image and checks that the relay starts
as 99:100 with settings left empty, answers `/health`, `/ready` and `/metrics`,
shows its Console hint, and that a Paseo daemon pointed at it connects and puts the
relay's public address in its pairing link.

The relay's commit is pinned in the Dockerfile as a full commit id, which git
checks out exactly, and the relay's own `mix.lock` pins every dependency by
checksum. Every 6 hours `.github/workflows/paseo-bump.yml` compares the relay's
`main` branch with the pin and, when it has moved, opens a pull request that
bumps it and runs the build against it. Merging that pull request publishes the
image to Docker Hub as `originalbyteme/unraid-paseo-relay`, tagged with the first 12
characters of the commit and `latest`; closing it skips that commit.

## Credits

The relay is made by the [Paseo](https://github.com/getpaseo/paseo-relay)
project and is Apache License 2.0 licensed. The template reuses Paseo's app icon
(`assets/brand/app-icons/paseo-lit.png`, Copyright (c) 2025-present Mohamed
Boudra), under [Paseo's Apache License 2.0](https://github.com/getpaseo/paseo/blob/main/LICENSE).
This repository is MIT licensed.
