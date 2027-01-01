# parapage

Overleaf on Flatcar with Podman Quadlets: a self-hosted Overleaf Community Edition that builds, backs up and updates itself:

- **GitHub Actions** adds our patches to an official Overleaf release, tests the result, then publishes it to GHCR together with MongoDB and Valkey.
- **Flatcar Container Linux** runs the images as Podman Quadlets. Every night it takes a cold backup and, only if that succeeds, updates with rollback.
- **Added to Overleaf CE:** sandboxed compiles, track changes and comments, and a symbol palette (`patches/`), plus a template gallery, linked in the top menu.

## Set up

### 1. Publish the images

Push this repository to GitHub, then run the **Build** workflow by hand (Actions tab) with **bootstrap** ticked. That is only needed once. Runs triggered by a push fail until then, because the MongoDB guardrail has nothing to compare against.

The server pulls the images without credentials, so `parapage`, `parapage-mongo` and `parapage-valkey` have to be public. From a public repository they are; otherwise change it in their package settings.

### 2. Automatic updates

Dependabot needs no setup: it reads `.github/dependabot.yml`. It opens pull requests for new versions: one for Overleaf, one for the databases together, and one for all GitHub Actions together. Each merges itself if every test passes and nothing but versions changed, and the result is published right away. Repaired patches always wait for your review. If the `active` branch is protected, allow GitHub Actions to merge.

### 3. Render the server config

Requires [butane](https://github.com/coreos/butane/releases).

```bash
cp flatcar/site.env.example flatcar/site.env
cp flatcar/backup.env.example flatcar/backup.env
cp flatcar/acme.env.example flatcar/acme.env
```

Fill in all three files, then:

```bash
flatcar/render.sh
```

This writes `flatcar/build/parapage.ign`. It contains your backup and DNS credentials, so treat it as a secret. The filled-in files are ignored by git.

### 4. Boot Flatcar

Make the domain resolve to the server on your network, for example with a hostname entry in your router. The server does not have to be reachable from the internet. Then provision an amd64 Flatcar machine with `parapage.ign` as its Ignition config. The first boot downloads several GB of TeX Live; compiles fail until `ol-texlive-image.service` has finished.

Create the admin account straight away at `https://<domain>/launchpad`. Until you do, anyone can.

## Operate

| Task | Command |
| --- | --- |
| Status | `systemctl list-units 'ol-*' 'overleaf-*'` |
| Overleaf logs | `sudo podman exec ol-app tail -n 100 /var/log/overleaf/web.log` |
| Back up (and update) now | `sudo systemctl start overleaf-backup.service` |
| List backups | `sudo /opt/overleaf/bin/ol-restic.sh snapshots` |
| Restore a backup | `sudo /opt/overleaf/bin/ol-restore.sh [snapshot-id]` |

- **Settings** such as SMTP go in `/etc/overleaf/overleaf.env`; then run `sudo systemctl restart ol-app`. Ignition only runs on first boot, so repeat lasting changes in this repository.
- **HTTPS certificate:** `ol-cert.timer` checks daily and renews through a DNS record, using the settings in `/etc/overleaf/acme.env`. To see the last run: `journalctl -u ol-cert`. To use certificates from elsewhere, disable `ol-cert.timer` and `ol-cert.service`, and put `fullchain.pem` and `privkey.pem` in `/var/lib/ol/live/certs/`.
- **Backups** need free disk space equal to the size of `/var/lib/ol/live`, for the staging copy. Old snapshots are never deleted; prune with `ol-restic.sh forget --keep-daily 14 --prune` or similar.
- **`sftp:` repositories:** put the key, `config` and `known_hosts` in `/etc/overleaf/restic-ssh/`.
- **Templates:** each folder or ZIP in `/var/lib/ol/live/sftp/templates/` is a template, and its name is the title. For a picture, add `preview.png` inside the folder, or `<name>.png` next to the ZIP. To manage them from your computer, connect with an SFTP program such as Cyberduck: server `<domain>`, port 22, user `templates`, and the password from `site.env`. That user sees the template folder and nothing else.
- **Changing that password:** run `openssl passwd -6`, then `sudo usermod -p '<the result>' templates`. SSH is meant for your own network, so do not open port 22 in your router.
- **TeX Live:** the image is pinned by digest. To change it, edit `ol-texlive.image` and the matching lines in `ol-app.container`.

Updates and rollbacks are covered in [UPGRADES.md](UPGRADES.md).

## Security

Sandboxed compiles start sibling containers, so `ol-app` has the root Podman socket. Compiles are isolated from Overleaf and from each other, but whoever takes over the Overleaf container controls the server. Use a dedicated machine.

## Layout

- `Dockerfile`: the official Overleaf release in use, plus `patches/`
- `databases/Dockerfile`: the MongoDB and Valkey releases published with it
- `ci/`, `.github/`: building, testing, publishing, and scripts that help carry patches over to new releases
- `flatcar/`: Butane config, Quadlets, systemd units, scripts and Caddyfile
- `gallery/`: the template gallery, static files only; `fflate-0.8.4.js` is unmodified from npm
