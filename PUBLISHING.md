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

   For a prerelease, `melos version` writes a `## <version>` list of commit
   subjects above each `## Unreleased` section, and a dated section at the top
   of the root changelog. Delete those generated sections, then rename each
   `## Unreleased` heading to `## <version>`. Give a package without
   unreleased notes a `## <version>` section that names the `ack` version it
   requires, as its `## 2.0.0-beta.5` section does. The tag check does not
   fail for a leftover `## Unreleased` heading, and a published changelog
   section cannot be changed.

   Raise sibling `ack` constraints to the release version. For 2.0.0, set
   `ack: ^2.0.0` in the four sibling packages. In `example/pubspec.yaml`, set
   `ack: ^2.0.0` and `ack_generator: ^2.0.0`. Update installation snippets to
   match each package's version. Under `plugins/ack`, bump the Claude, Codex,
   and Cursor `plugin.json` versions, the baseline constraint in
   `skills/using-ack/SKILL.md`, and the version-matched repository links in the
   skills to the new release tag.

   Update the documented version in `docs.json` (`variables.versions.default`
   and `isPrerelease`), the root `README.md`, `llms.txt`, `SUPPORT.md`, and the
   guides under `docs/`. For a stable release, a root test fails while any
   tracked file other than the changelogs and the files under the root `test/`
   directory still names a prerelease of that version. `ARCHITECTURE.md` and the
   migration guide may name one in a sentence, but not in a dependency
   constraint or a link.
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
or republish different contents under an existing version. If a rerun cannot
finish, [recover from the incomplete release](#recover-from-an-incomplete-release).

After all five exact versions are visible, create the GitHub Release from the
existing tag using the prepared release notes. Mark it as a prerelease for a
prerelease tag. Open a new `## Unreleased` changelog section for the next code
change and preserve all published notes.

After a stable release, raise `API_BASELINE_VERSION` in
`.github/workflows/preflight.yml` to that version in the first PR. After the
first stable release of a major line, the API check keeps accepting every
breaking change until the baseline is raised.

## Recover from an incomplete release

Rerun the failed jobs on the same tag first. When the failure needs a change in
the repository, the tag cannot finish: its contents are fixed, and pub.dev
never replaces an uploaded version. This happens, for example, when `ack` is
uploaded and `ack_generator` then fails its analysis against the hosted
dependencies.

Find out which packages were uploaded. Each line of this output ends in `true`
when pub.dev has that version of the package, and in `false` when it does not:

```sh
for package in ack ack_generator ack_json_schema_builder ack_mcp_dart ack_firebase_ai; do
  printf '%s: ' "$package"
  dart scripts/pub_release_status.dart "$package" 2.0.0
done
```

The tag exists in every case, because pushing it starts the workflow. A GitHub
Release exists only if someone created it by hand: no workflow creates one.

### Some packages were uploaded

Finish with the next patch version of all five packages: `2.0.1` after an
incomplete `2.0.0`, or the next prerelease after an incomplete prerelease. The
uploaded packages get the new version too, because all five share one version
and one tag.

1. Keep the tag and the uploaded versions. Do not create a GitHub Release for
   the incomplete version.
2. Fix the cause on `main` in a reviewed PR.
3. Prepare the release PR for the new version as described above. Make these
   changes in it as well:
   - In the changelog of each package that was not uploaded, say that the
     incomplete version was never published.
   - Keep `API_BASELINE_VERSION`. The API check needs the baseline version of
     every package, so an incomplete version cannot be the baseline.
   - If the incomplete version is the first stable version of a major line
     (`X.0.0`), add it to `incompleteAckReleases` in
     `scripts/src/workspace_packages.dart`. Without that entry, a root test
     requires a baseline from the `X` line. With it, the API check still
     compares against the previous major line and accepts every breaking
     change, so compare each uploaded package with its incomplete version
     yourself:

     ```sh
     dart scripts/api_check.dart ack 2.0.0
     ```

     The command must report `ack: API check completed` and exit with 0. It
     fails when the API differs in a way that a patch version cannot carry, and
     lists the differences in `api-compat-ack-vs-2.0.0.md`.
4. Publish the new version as described above. The publish dry run reports an
   advisory version-skip hint for each package that was not uploaded.
5. If the new version is stable, raise `API_BASELINE_VERSION` to it in the
   first PR after the release.

The versions uploaded before the stop stay published. Retract one only for the
reasons in [Fix or retract a defective version](#fix-or-retract-a-defective-version).

### Nothing was uploaded

This is the case when the tag verification, the preflight, or the approval
fails, and when `ack` fails before its upload: every other package waits for
`ack`.

Release the next version with the steps above. The pushed tag stays as it is.
Every changelog then says that the skipped version was never published, and
step 3 has no uploaded package to compare.

Reusing the version instead means deleting the pushed tag and creating it again
on the fixed commit. Only the repository owner decides that. A clone or fork
that fetched the tag keeps the old commit, repository rules can refuse the
change, and this guide never moves a tag in any other case.

## Fix or retract a defective version

pub.dev keeps every published version, so the remedy for a defect is a fixed
version: release the next patch version of all five packages. Consumers on a
caret constraint receive it with their next `dart pub upgrade`.

Also retract the defective version when the fixed version does not keep new
consumers away from it. The main case is a missing or too wide dependency
constraint: the solver can still select the old version after a newer one
exists. For other defects, prefer the fixed version alone, because a retraction
can leave consumers with a resolution failure until they change their
dependencies.
[pub.dev's retraction rules](https://dart.dev/tools/pub/publishing#retract)
apply:

- A version can be retracted within seven days of its publication, and restored
  within seven days of its retraction. Confirm both limits on that page before
  you rely on them.
- Retraction does not delete. pub.dev lists the version as retracted, and
  version solving skips it unless a project already has it in `pubspec.lock` or
  pins it in `dependency_overrides`.
- An uploader of the package, or an admin of its verified publisher, retracts
  or restores a version on the **Admin** tab of the package page. Each of the
  five packages has its own page: retract the version in every package that has
  the defect.

Publish the fixed version first when you can, so that consumers have a version
to move to.

Nothing returns pub.dev to its state before the upload. What you can restore is
the version that consumers resolve:

- After the fixed version is published, `dart pub upgrade <package>` selects it.
- After a retraction, a new resolution selects the newest version that is not
  retracted and that the consumer's constraint allows. A project that locked
  the retracted version keeps it until it runs `dart pub upgrade <package>`.
- When the constraint allows no other version, such as `^2.0.0` while `2.0.0`
  is the only 2.x release, resolution fails. The consumer returns to the
  previous release by constraining `ack` and every `ack_*` package they use to
  its last good version, such as `^1.7.1`. The same constraint is the
  workaround while a defective version is not retracted and has no fix.

Tell consumers which case applies. Edit the GitHub Release of the defective
version to name the defect, the fixed version, and the constraint to use until
they upgrade. Keep the release and its tag. For a vulnerability, follow
[SECURITY.md](SECURITY.md).

## Retire a package

A retired package stays on pub.dev, so mark it as
[discontinued](https://dart.dev/tools/pub/publishing#discontinue). An uploader
of the package, or an admin of its verified publisher, sets the mark on the
**Admin** tab of the package page and can suggest a replacement there. Existing
projects keep resolving the package; pub.dev shows a discontinued badge and
leaves the package out of search results.

`ack_annotations` was retired in 1.7.0, when `ack` took over its annotations,
and is not marked yet. Its owner should mark it as discontinued with `ack` as
the suggested replacement.
