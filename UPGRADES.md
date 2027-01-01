# Upgrades and rollbacks

## How updates flow

1. **Bump.** Dependabot checks daily for new Overleaf, MongoDB and Valkey releases and opens a pull request that changes the `FROM` lines of `Dockerfile` or `databases/Dockerfile`. If every test passes, it merges itself and starts the run that publishes it.
2. **Gate.** `build.yml` builds the official release plus patches. Nothing is merged or published unless the patches apply, MongoDB moves by at most one major version, `/login` answers within two minutes, and the added features work in a real browser: sandboxed compile, comments, tracked changes, the symbol palette and the template gallery.
3. **Publish.** Immutable tags are pushed first, then `:latest` moves for all three images:
   - `parapage:<version>-<patches hash>`
   - `parapage-mongo:<version>-<digest>`
   - `parapage-valkey:<version>-<digest>`
4. **Back up.** At 03:15 UTC the server stops the stack, copies `/var/lib/ol/live`, starts it again, uploads the copy to Restic and verifies the repository.
5. **Update.** Only after a successful backup, `overleaf-update.service` runs `podman auto-update --rollback=true`. A new image counts as started once its health check passes (the login page for Overleaf, a writable primary for MongoDB). Otherwise Podman returns to the previous image.

## When a new release breaks a patch

The pull request turns red and stays open; servers keep the release they have. Small releases rarely do this, larger ones (6.4 to 6.5) may. To repair it, with the old and the new version:

```bash
ci/port-start.sh 6.4.2 6.5.0 /tmp/port
```

This puts both releases in `/tmp/port/old` and `/tmp/port/new`, with one commit per patch, and moves changes whose place is unambiguous. It lists the rest in `/tmp/port/unplaced.txt`, with the details in `.rej` files. Edit the files in `/tmp/port/new`, delete the `.rej` files, and write the new patches:

```bash
ci/port-export.sh /tmp/port /tmp/patches
```

It also says whether our edits are still the same as before. Copy the result to `patches/` and push it to the pull request's branch.

A patch can apply and still be broken, as the sandbox patch was on 6.4. The tests show that; look for what changed between `old` and `new` around the code it uses.

## Databases

Nothing to change by hand. New versions are only published if the tests pass.

- **MongoDB:** Dependabot proposes the releases within the current line (8.0.x). Larger steps follow Overleaf: if [Overleaf's Toolkit](https://github.com/overleaf/toolkit/blob/master/lib/config-seed/overleaf.rc) has another line for the Overleaf release in use, the next build uses it and writes it to `databases/Dockerfile`.
- **Valkey:** Dependabot proposes every release. Overleaf does not officially support Valkey, which takes the place of Redis here. If a new major version misbehaves, the old one may be unable to read its files; then restore the backup (option A).

## MongoDB major versions and FCV

- **One major at a time** (8.0 to 9.0, never 8.0 to 10.0), and never backwards. CI enforces this.
- **FCV follows the binary.** The `ol-mongo` health check (`flatcar/mongo/health.js`) initiates the replica set and raises `featureCompatibilityVersion` to the running version as soon as MongoDB is a writable primary.
- **Automatic rollback cannot cross a major upgrade.** Once FCV has been raised, the older MongoDB refuses to start on the data. Use one of the procedures below.

To postpone the FCV bump, run this before the update:

```bash
sudo touch /etc/overleaf/mongo/hold-fcv
```

## Rolling back

Always pin the old version first, or the next nightly update installs the new one again. On the server, edit `Image=` in `/etc/containers/systemd/ol-app.container` (or `ol-mongo`, `ol-valkey`) to an immutable tag, then:

```bash
sudo systemctl daemon-reload
```

### Overleaf or Valkey

```bash
sudo systemctl restart ol-app
```

If the newer Overleaf ran database migrations, restore the backup from before the update as well (option A).

### Option A: restore the pre-update backup

The cleanest way back; work since that backup is lost. Pin the old images, then:

```bash
sudo /opt/overleaf/bin/ol-restic.sh snapshots
```

```bash
sudo /opt/overleaf/bin/ol-restore.sh <snapshot-id>
```

The replaced state is kept as `/var/lib/ol/live.before-<timestamp>`; delete it once you are happy. The same command recovers onto a new machine provisioned with the same `parapage.ign`. Give the snapshot ID there: `latest` may already be a backup of the new, empty machine.

### Option B: downgrade MongoDB in place

Keeps recent work, if the MongoDB release supports downgrading FCV. The example goes back to 8.0. Do not run a backup in between.

1. Stop the health check from raising FCV again:
   ```bash
   sudo touch /etc/overleaf/mongo/hold-fcv
   ```
2. Dry run. MongoDB 8.0 itself does not know `dryRun`; skip this step if it is rejected as an unknown field:
   ```bash
   sudo podman exec ol-mongo mongosh --quiet --eval 'db.adminCommand({ setFeatureCompatibilityVersion: "8.0", confirm: true, dryRun: true })'
   ```
3. If that reports `ok: 1`, apply it:
   ```bash
   sudo podman exec ol-mongo mongosh --quiet --eval 'db.adminCommand({ setFeatureCompatibilityVersion: "8.0", confirm: true })'
   ```
4. Set `Image=` in `/etc/containers/systemd/ol-mongo.container` to the old immutable tag and restart:
   ```bash
   sudo systemctl daemon-reload
   ```
   ```bash
   sudo systemctl restart ol-mongo
   ```
5. Remove `hold-fcv` when you upgrade again.
