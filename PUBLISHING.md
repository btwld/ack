# Publishing Guide

ACK uses a coordinated release: all five publishable packages share one version
and a single `v<version>` tag. GitHub Actions publishes dependencies before their
consumers using pub.dev OIDC credentials and the protected `Production`
environment. A release-preparation PR does not publish anything.

## Version policy

Use SemVer for the combined public API: patch for compatible fixes, minor for
new compatible features/packages, and major when any stable public API breaks.
For 1.7.0, the imported-pattern Unicode behavior change is a deliberately
accepted exception to this major-version policy.

Current features and migrations belong in the package changelogs and
[the migration guide](docs/getting-started/migration-guide.mdx). The 2.0 release
preflight compares against the published 1.7.0 API baseline.

Melos **8.x** is configured with `mode: fixed` and `workspaceTag: true`, matching
this repository's release-tag verifier. `smartDependents: true` preserves
compatible dependency minimums instead of forcing unnecessary upgrades.
For example, packages at 1.3.0 can still declare `ack: ^1.2.0` when they use only
1.2 APIs. Raise that minimum when a consumer actually requires a newer API.

Pub workspaces manage one local dependency resolution, not package versions.
Keep hosted version constraints on sibling dependencies and `resolution:
workspace` in members; do not add local path overrides to publishable manifests.
Keep the explicit workspace paths aligned with the package list. The supported
floor is Dart 3.13.0 (Flutter 3.47.0 for the Firebase adapter); preflight checks
those versions separately. The root and `ack_example` are private and are not
part of the five-package release.

References: [Melos versioning](https://melos.invertase.dev/commands/version),
[pub workspaces](https://dart.dev/tools/pub/workspaces), and
[pub versioning](https://dart.dev/tools/pub/versioning).

## Prepare a release PR

1. Check pub.dev and tags before selecting the version; published versions and
   their changelog sections are immutable.
2. Branch from the current `origin/main` for a stable release. For a prerelease,
   you can also branch from `origin/release/<major>.<minor>`. Resolve dependencies.

   ```sh
   dart pub get
   ```

3. Preview/prepare a coordinated version without creating commits or tags:

   ```sh
   dart run melos version --manual-version=ack:2.0.0 --yes --no-git-commit-version
   ```

   Use the named flag, not a positional package argument: the positional form
   selects a package instead of requesting a coordinated version. Choose the
   next SemVer value for later releases. Normal automatic selection is also available with
   `dart run melos version --yes --no-git-commit-version` after reviewing commits.
   Do not pass `--all`: that would include private packages. Melos fetches tags
   through Git; a new local branch needs an upstream before this command runs.

4. Review generated changelogs and preserve every published section. Write each
   package's `## 2.0.0` entry as a net summary of changes since the last stable
   release, 1.7.1. Use the Unreleased notes and include changes from prereleases
   that still apply to 2.0.0.

   Raise sibling `ack` constraints to the release version. For 2.0.0, set
   `ack: ^2.0.0` in the four sibling packages. In `example/pubspec.yaml`, set
   `ack: ^2.0.0` and `ack_generator: ^2.0.0`. Update installation snippets to
   match each package's version. Under `plugins/ack`, bump the Claude, Codex,
   and Cursor `plugin.json` versions, the baseline constraint in
   `skills/using-ack/SKILL.md`, and the version-matched repository links in the
   skills to the new release tag.

   Update the documented version in `docs.json` (`variables.versions.default`
   and `isPrerelease`), the root `README.md`, `llms.txt`, `SUPPORT.md`, and the
   guides under `docs/`. For a stable release, a root test fails while any file
   other than the changelogs, `ARCHITECTURE.md`, and the migration guide still
   names a prerelease of that version.
5. Compare against the stable API baseline configured by `API_BASELINE_VERSION`
   in `.github/workflows/preflight.yml` (currently `1.7.0`). Keep that baseline
   through prereleases. A new major version permits every breaking change, so
   while `X.0.0` and its prereleases are compared against the previous major,
   the check lists breaking changes in its report but does not fail on them:
   read the report. Raise the baseline in the first PR after the stable
   release. A root test fails when a later version still uses a baseline from
   the previous major. Record a new package's actual first release in
   `ackPackageFirstReleases` in `scripts/src/workspace_packages.dart`. Checks
   skip only older baselines. `ack_mcp_dart` first released at 1.3.0.
6. Commit the reviewed version, changelog, and documentation changes locally
   before the publish dry run. Pub treats modified tracked package files as a
   warning, and this repository requires zero warnings.
7. Validate the complete release from that clean commit:

   ```sh
   dart scripts/verify_release_tag.dart v2.0.0 --skip-ancestry
   dart run melos run ci
   dart scripts/api_check.dart 1.7.0
   dart scripts/publish_dry_run.dart
   dart run melos run validate-jsonschema:batch
   ```

   `--skip-ancestry` is only for preparing a version before the tag exists.
   The workflow requires stable tags to be reachable from `origin/main`. For
   prerelease tags, it also accepts commits on the matching
   `origin/release/<major>.<minor>` branch.
   Preflight also checks the minimum Dart and Flutter SDKs separately and
   verifies deterministic generation. Hosted dependency analysis runs during
   publication, after approval, once each package's dependencies are on pub.dev.
   Use a new or empty output directory for each local staging command.
8. Review and merge the release PR before creating the tag.

## First publication of a new package

[pub.dev requires a manual first upload](https://dart.dev/tools/pub/automated-publishing)
before OIDC can publish a new package. After its integration PR is reviewed and
merged, stage and validate the package against hosted dependencies as described
above, then follow pub's authentication prompt using an authorized uploader.
A supported token-based alternative is `dart pub token add https://pub.dev`.
Enable automated publishing for `btwld/ack`, `v{{version}}`, and `Production`
before the coordinated tag release. Existing packages need no manual bootstrap;
see [the historical MCP bootstrap](https://github.com/btwld/ack/blob/0adeb31d39ceb64dd71db07eae88dc18c8254439/PUBLISHING.md#historical-first-publication-of-ack_mcp_dart)
for the original procedure.

## Publish the coordinated release

After the release commit's CI/preflight succeeds:

```sh
git fetch origin main --tags
# Substitute the exact reviewed release merge commit.
git tag -a v2.0.0 <release-merge-sha> -m 'Ack 2.0.0'
dart scripts/verify_release_tag.dart v2.0.0 --main-ref=origin/main
git push origin v2.0.0
```

Use the reviewed merge commit on `origin/main` after CI passes. For a prerelease,
substitute the prerelease version and tag in the commands above. If its reviewed
merge commit is on `release/<major>.<minor>`, fetch that branch and verify the tag
with `--main-ref=origin/release/<major>.<minor>` before pushing it.

Pushing the tag triggers `.github/workflows/release.yml`; there is no Melos
publish/release script. The workflow verifies the tag, reruns release preflight,
and publishes in dependency order:

1. `ack`
2. `ack_generator`
3. `ack_json_schema_builder`, `ack_mcp_dart`, `ack_firebase_ai`

Each package resolves and analyzes a staged copy against pub.dev, runs tests,
and passes a zero-warning publish dry run. `dart-lang/setup-dart` provisions the
short-lived OIDC credential immediately before upload; no permanent `PUB_TOKEN`
secret is required. The workflow pauses once, after preflight, at the
`Release` environment; approve that deployment to publish every package.
`Production` keeps its `v*` tag policy for pub.dev OIDC but has no reviewers,
so the publish stages do not ask again.

The workflow checks exact versions on pub.dev and skips upload/OIDC provisioning
for versions already published, while retaining validation. This handles the
manually bootstrapped MCP adapter and retries after a partially completed
release. Network/server failures stop the job instead of being mistaken for a
missing version. Rerun failed jobs on the **same tag**; never move a published tag
or republish different contents under an existing version.

After all five exact versions are visible, create the GitHub Release from the
existing tag using the prepared release notes. Mark it as a prerelease for a
prerelease tag. Open a new `## Unreleased` changelog section for the next code
change and preserve all published notes.

After a stable release, raise `API_BASELINE_VERSION` in
`.github/workflows/preflight.yml` to that version in the first PR. After the
first stable release of a major line, the API check keeps accepting every
breaking change until the baseline is raised.
