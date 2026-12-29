# Umarell's own checks

`cassettes` and `escapes` are part of umarell and need nothing installed. Both are advisory: they print what they found and leave the exit status alone. `cassettes` fails the run on a finding when [`.umarell.yml`](configuration.md#umarellyml) sets `cassettes.advisory: false`. To leave one out, run `umarell --except cassettes`.

Both need a git repository, except `cassettes` when you name the files to check.

## cassettes

Looks for what a VCR cassette should not hold when you commit it:

```
$ umarell --only cassettes
==> Running cassettes

==> cassettes: advisory in 0.0s
spec/cassettes/a.yml: (credential-header) request header Authorization is recorded, filter it
spec/cassettes/a.yml: (set-cookie) response header Set-Cookie is recorded, drop it
spec/cassettes/a.yml: (status-0) response status 0, a failed recording
Cassette offenses: 3

cassettes  advisory  0.0s
```

| Rule | Reports |
| --- | --- |
| `credential-header` | a request header whose name says it carries a credential and whose value has no placeholder |
| `credential-parameter` | a query parameter of the request URI, by the same rule as a header |
| `set-cookie` | a recorded `Set-Cookie` response header |
| `status-0` | a response with status 0, a failed recording |
| `no-interactions` | a cassette with no interactions |
| `unreadable` | a file umarell cannot read as a cassette. It loads each one as plain data |

A name says it carries a credential when it is `Authorization`, `Proxy-Authorization` or `Cookie`, or contains `key`, `token`, `secret` or `signature`. A placeholder is a `<PLACEHOLDER>` such as the one VCR's `filter_sensitive_data` writes. In a URI it can be encoded, as in `%3CPLACEHOLDER%3E`.

The rule goes by the name alone, so it also reports a parameter such as `page_token` or `sort_key`. The check does not look for credentials in the rest of the URI or in bodies. It never prints a value.

A cassette is a YAML file with an `http_interactions` key. On a whole project the check reads every cassette git does not ignore, tracked or not. With `-m`, `--changed` or targets it reads the cassettes among the selected files.

## escapes

Lists the lines a change adds that silence a tool. It compares the selected files with the base, so it runs with `-m`, `--changed` or targets, and is skipped on a whole project:

```
$ umarell --changed --only escapes
==> Running escapes

==> escapes: advisory in 0.0s
.rubocop_todo.yml:1: (rubocop) lines added to the ignore file: 2
app/controllers/posts_controller.rb:6: (rubocop) # rubocop:disable Security/Eval
.umarell.yml: (qlty) smells limit was 5, now 197
Suppressions added since main: 3, advisory

escapes  advisory  0.0s
```

It reports three kinds of suppression:

* A comment: `rubocop:disable`, `rubocop:todo`, `:reek:`, `:nocov:`, `simplecov:disable`, `shellcheck disable=`, `hadolint ignore=`, `hadolint global ignore=`, `zizmor: ignore`, `erblint:disable`, `trufflehog:ignore`, `biome-ignore`, `herb:disable` or `herb:linter ignore`.
* Lines added to `.rubocop_todo.yml`, `config/brakeman.ignore`, `.bundler-audit.yml` or `config/bundler-audit.yml`, comments aside.
* A [Qlty limit](configuration.md#umarellyml) raised or removed in `.umarell.yml`. When `-m` or `--changed` selects a deleted `.umarell.yml`, its limits count as removed.

A line that moved or was edited counts as added.
