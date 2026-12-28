# Contributing to Ack

Thanks for helping improve Ack. Keep changes focused, tested, and easy to
review. By participating, you agree to follow the
[Code of Conduct](./CODE_OF_CONDUCT.md).

## Development setup

```bash
dart pub get
dart run melos bootstrap
```

Ack uses a Melos workspace. Run commands from the repository root unless a
package README says otherwise.

## Before opening a PR

1. Keep the change scoped to one problem.
2. Add or update tests for behavior changes.
3. Update docs or README snippets when public APIs, examples, or setup steps
   change.
4. Run the relevant checks:

```bash
dart run melos run analyze
dart run melos run test
```

The full test flow checks the agent skill manifests and compiles and exercises
their Dart examples. It also checks every Dart fence in the root `README.md`,
`docs/**/*.mdx` and `packages/*/README.md`. Public examples compile together,
including generated model parts. The compilation check also runs selected
offline assertions.

Public Dart fences must contain a standalone `main()`, declare a wrapper with
`compile=<wrapper>` after the `dart` fence language, or have a visible
`**Compile check skipped:**` reason immediately before the fence. See
`test/documentation/public_snippet_wrappers.dart` for wrappers and their fixture
context. Run `dart test test/documentation` after bootstrap with Flutter on
`PATH`.

CI also runs the whole `packages/ack` suite in Chrome. Start a test file that
uses `dart:io` with `@TestOn('vm')` and `library;`, or the Chrome run fails.

For code generation changes, also run:

```bash
dart run melos run test:gen
```

The generator suite is memory-heavy: nine test files tagged `integration`
run real `build_runner` builds in temporary packages. For a quick check while
iterating, skip them:

```bash
dart run melos run test:gen:unit
```

Run the full `test:gen` before opening the PR. Run one generator suite at a
time on a machine; running it from several checkouts in parallel can exhaust
memory.
Tag any new test that runs a real `build_runner` build with
`@Tags(['integration'])`.

For JSON Schema export changes, also run:

```bash
dart run melos run validate-jsonschema
```

## Commit style

Use Conventional Commits, for example:

```text
feat(ack): add schema helper
fix(generator): preserve nullable list getters
docs: clarify codec examples
```

Use `!` or a `BREAKING CHANGE:` footer for breaking API changes.

## Release notes

User-facing changes should update the relevant package `CHANGELOG.md`. Release
publishing is handled by maintainers through `PUBLISHING.md`.

## Getting help and reporting security issues

Use [SUPPORT.md](./SUPPORT.md) for questions and public bug reports. Follow
[SECURITY.md](./SECURITY.md) for vulnerabilities; do not disclose suspected
security issues in a public issue.
