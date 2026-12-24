# Security Policy

## Supported versions

Security fixes are made for the latest released Ack version. Users should
upgrade to the newest compatible release before reporting a problem or asking
for a backport. Older release lines may receive fixes at the maintainers'
discretion.

## Reporting a vulnerability

Do not report a suspected vulnerability in a public GitHub issue.

Use GitHub private vulnerability reporting: open the repository's
[Security tab](https://github.com/btwld/ack/security) and choose
"Report a vulnerability". Include:

- the affected package and version;
- a clear description of the impact;
- steps or a minimal program that reproduces the issue;
- any known workarounds; and
- whether the report or exploit details have been shared elsewhere.

If you cannot use private vulnerability reporting, contact the repository
owner privately through the contact methods on their
[GitHub profile](https://github.com/btwld). If no private contact method is
available, open an issue that requests a private security contact without
including vulnerability details.

Please allow maintainers time to confirm the report and coordinate a fix before
public disclosure. If the report is accepted, the project will credit the
reporter unless they prefer to remain anonymous.

## Trusted and untrusted input

Ack validates values you do not trust. The schema itself is trusted input:

- A regular expression passed to `matches()` must come from you, not from a
  user. A pattern that backtracks heavily can take seconds on a short string:
  in a test, `Ack.string().matches(r'^(a+)+$')` took over one second on a
  25-character string and over 25 seconds on a 29-character string. A length
  rule on the same schema does not prevent that, because Ack evaluates every
  constraint to report all violations.
- A schema document passed to `Ack.fromJsonSchema` must come from a source
  you trust. A `pattern` keyword costs as much as `matches()`, and a
  `$dynamicRef` cycle or a deeply nested document can overflow the stack. The
  [JSON Schema guide](docs/guides/json-schema-integration.mdx) lists the
  import limits.

## Scope

Security reports should describe a concrete confidentiality, integrity, or
availability impact. General bugs, unexpected validation results, and feature
requests belong in the public [issue tracker](https://github.com/btwld/ack/issues).
