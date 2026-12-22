# Releasing the mlmmj container

The project is released as two images with one shared version, using
[Semantic Versioning](https://semver.org) (0.x before 1.0). **Every merge into `master` that changes
an image is a release.** Merges that only touch documentation
or CI build nothing new; they are listed in the next real release. Merging a pull request is the
approval; there is no manual release step.

Releases are switched on with the repository variable `RELEASE_ENABLED`. As long as it is not `true`
(before the first release), the Build workflow only builds and tests, and the package update does not
run.

## Images

| Image | Contents | Files |
|---|---|---|
| `ghcr.io/motwok/mlmmj` | mlmmj and Postfix (mail) | `bin/`, `Dockerfile`, `packages/mlmmj.txt` |
| `ghcr.io/motwok/mlmmj-web` | web interface | `web/`, `packages/web.txt` |

Both have the tags `:latest` and `:X.Y.Z`, are based on Debian stable and are built for `linux/amd64`
and `linux/arm64`.

**One version for both.** A release rebuilds only the image whose files changed since the last
release. The other image gets the new version tag on its previous digest, without a rebuild: `:X.Y.Z`
of both images always belongs together, and a deployment of the unchanged image sees the same digest
and is not restarted. Its `version` command still shows the version it was built as.

## Workflows at a glance

| Workflow | File | Trigger | What it does |
|---|---|---|---|
| **Build** | `build.yml` | PR, push to `master`, started by the auto-merge | shellcheck and the smoke test of both images on `amd64` and `arm64`; on `master` a release if an image changed. |
| **Publish** | `publish.yml` | called by Build | Pushes the changed images for both platforms, tags the unchanged one, smoke-tests the pushed images together, moves `:latest`, publishes the release. |
| **Package update** | `packages.yml` | nightly (security), weekly on Sunday (all), manual (all) | Asks apt in each published image for updates, without a build. Nightly only security updates count; weekly every update and any difference between `packages/` and the image. Only for the images with updates it builds them, writes their package versions to `packages/` and opens a PR. |
| **Release Drafter** | `release-drafter.yml` | PR events | Labels pull requests from their Conventional Commit titles. |
| **Dependabot** | `.github/dependabot.yml` | daily | Opens PRs for the base image of both images and the GitHub Actions used. |
| **Merge green update PRs** | `dependabot-automerge.yml` | daily, manual | Merges the green Dependabot and package PRs, then starts **Build** on `master`. |

Image-relevant files are listed in the table under Images.

## Release flow

```mermaid
flowchart LR
  O[maintainer merges a PR] --> M[master]
  D[Dependabot PR, merged when green] --> M
  U[package update PR, merged when green] --> M
  M --> C{image-relevant files<br/>changed since last release?}
  C -- "no (docs, CI, tests)" --> Q[no release,<br/>listed in the next one]
  C -- yes --> B[build the changed images]
  B --> G[push :X.Y.Z,<br/>tag the unchanged image]
  G --> T{smoke test of<br/>the pushed images}
  T -- ok --> R[publish release vX.Y.Z,<br/>move :latest]
  T -- fails --> N[no release, :latest unchanged]
```

If the smoke test of the pushed images fails, there is no release and `:latest` stays unchanged.

## Version numbers

| Labels | Version step |
|---|---|
| `breaking` | major |
| `feature`, `enhancement` | minor |
| anything else (`fix`, `docs`, `chore`, `dependencies`, no label) | patch |

Labels are set automatically from Conventional Commit titles. Pull requests from forks are the
exception, because their token is read-only: set the label by hand before merging.

## Dependency updates are released automatically

**An update of the base image or of a Debian package in the image triggers a release on its own.**

- **Base image:** Dependabot opens the pull request; once green, the daily merge job merges it and
  starts the build.
- **Packages** (mlmmj, Postfix, Apache, PHP and everything else from Debian): Dependabot does not see
  them. The package update checks each published image with `apt-get -s upgrade`; that takes seconds and builds
  nothing. **Nightly** it reacts to security updates only (`Debian-Security`), **weekly on Sunday** to
  every update, for example a Debian point release. Only then does it build, record `packages/` and
  open `chore(deps): update image packages`. A security release takes along all other pending updates,
  because an image is always built from the current Debian state.

> **Risk:** a vulnerable or compromised dependency is shipped automatically as well.

What limits that risk: Dependabot waits **3 days** after a new version before proposing it (security
updates are not delayed), Debian packages come from Debian stable only, and there is no release without
a green smoke test of the pushed image. To control updates yourself, pin a version tag (`:X.Y.Z`).

## New Debian release

The move to a new Debian release is a pull request of its own and at least a minor release. It usually
brings a new mlmmj version; read its upgrade notes and back up `/var/spool/mlmmj` first.

## Rollback

Version tags are never rebuilt. Pin the deployment to an earlier version tag, then switch back to
`:latest` once a fixed release is published.
