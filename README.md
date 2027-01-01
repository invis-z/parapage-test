# parapage

Builds the container images for a self-hosted Overleaf Community Edition: an official Overleaf release plus `patches/`, tested and published to GHCR together with MongoDB and Valkey.

**Added to Overleaf CE:** sandboxed compiles, track changes and comments, and a symbol palette. [patches/README.md](patches/README.md) lists the sources.

| Image | Contents |
| --- | --- |
| `parapage` | Overleaf with the patches |
| `parapage-mongo` | the official MongoDB image, unchanged |
| `parapage-valkey` | the official Valkey image, unchanged |

Each has an immutable tag per version, and `latest`. All three `latest` tags only move after the tests passed with exactly these images: `/login` answers within two minutes, and every added feature works in a real browser.

## Set up

Push this repository to GitHub, then run the **Build** workflow by hand (Actions tab) with **bootstrap** ticked. That is only needed once. Runs triggered by a push fail until then, because the check against MongoDB downgrades has nothing to compare with.

To be pulled without credentials, the three packages have to be public. From a public repository they are; otherwise change it in their package settings.

## Updates

Dependabot needs no setup. It opens pull requests for new versions: one for Overleaf, one for the databases together, and one for all GitHub Actions together. Each merges itself if every test passes and nothing but versions changed, and the result is published right away. If the default branch is protected, allow GitHub Actions to merge.

- **MongoDB:** Dependabot proposes the releases within the current line (8.0.x). Larger steps follow Overleaf: if [Overleaf's Toolkit](https://github.com/overleaf/toolkit/blob/master/lib/config-seed/overleaf.rc) has another line for the Overleaf release in use, the next build uses it and writes it to `databases/Dockerfile`.
- **Valkey:** Dependabot proposes every release. Overleaf does not officially support Valkey, which takes the place of Redis here. If a new major version misbehaves, the old one may be unable to read its files; then only a backup helps.

MongoDB never moves by more than one major version at a time, and never backwards; the build refuses that.

## When a new release breaks a patch

The pull request turns red and stays open; `latest` keeps the release it has. Small releases rarely do this, larger ones (6.4 to 6.5) may. To repair it, with the old and the new version:

```bash
port/start.sh 6.4.2 6.5.0 /tmp/port
```

This puts the new release in `/tmp/port/new`, a git repository, and adds the patches as one commit each. Where one does not fit, git stops with a normal conflict. Solve it there, then let git go on:

```bash
git add -A -f && git cherry-pick --continue
```

Once all patches are in, make any other changes the new release needs, and write the patches:

```bash
port/export.sh /tmp/port /tmp/patches
```

It also says whether our edits are still the same as before. Copy the result to `patches/` and push it to the pull request's branch.

A patch can apply and still be broken, as the sandbox patch was on 6.4. The tests show that; look for what changed between `/tmp/port/old` and `/tmp/port/new` around the code it uses.

## Layout

- `Dockerfile`: the official Overleaf release in use, plus `patches/`
- `databases/Dockerfile`: the MongoDB and Valkey releases published with it
- `.github/workflows/build.yml`: what happens when; `ci/` has the scripts it runs
- `port/`: helps to carry the patches over to a new Overleaf release; the build does not use it
