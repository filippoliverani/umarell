# Umarell's own checks

`cassettes`, `escapes`, `npm-lockfile` and `specs` are part of umarell and need nothing installed. `npm-lockfile` fails the run on a finding. The other three are advisory: they print what they found and leave the exit status alone. `cassettes` and `escapes` fail the run on a finding when [`.umarell.yml`](configuration.md#umarellyml) sets `cassettes.advisory: false` or `escapes.advisory: false`. To leave one out, run `umarell --except cassettes`.

`escapes` needs a git repository, and so does `cassettes` unless you name the files to check.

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
| `credential-header` | a request header whose name says it carries a credential and whose value is not a placeholder |
| `credential-parameter` | a query parameter of the request URI, by the same rule as a header |
| `set-cookie` | a recorded `Set-Cookie` response header |
| `status-0` | a response with status 0, a failed recording |
| `no-interactions` | a cassette with no interactions |
| `unreadable` | a file umarell cannot read as a cassette. It loads each one as plain data |

A name says it carries a credential when it is `Authorization`, `Proxy-Authorization` or `Cookie`, or contains `key`, `token`, `secret` or `signature`. A value is filtered when the whole of it is one `<PLACEHOLDER>`, such as the one VCR's `filter_sensitive_data` writes, or `Basic`, `Bearer` or `Token` followed by one. `Bearer abc <TOKEN>` and `a=<A>; b=<B>` are reported, so filter the whole header there. In a URI the placeholder can be encoded, as in `%3CPLACEHOLDER%3E`.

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

* A comment: `rubocop:disable`, `rubocop:todo`, `:reek:`, `:nocov:`, `simplecov:disable`, `shellcheck disable=`, `hadolint ignore=`, `hadolint global ignore=`, `zizmor: ignore`, `erblint:disable`, `trufflehog:ignore`, `biome-ignore`, `herb:disable`, `herb:linter ignore` or `jscpd:ignore-start`. `trufflehog:ignore` and `jscpd:ignore-start` are listed wherever a line has them, also outside a comment. jscpd obeys its own there.
* Lines added to `.rubocop_todo.yml`, `config/brakeman.ignore`, `.bundler-audit.yml` or `config/bundler-audit.yml`, comments aside.
* A [Qlty limit](configuration.md#umarellyml) raised or removed in `.umarell.yml`. When `-m` or `--changed` selects a deleted `.umarell.yml`, its limits count as removed.

A line that moved or was edited counts as added.

## npm-lockfile

Checks where the packages of `package-lock.json` come from. It runs on a whole project, and under `-m`, `--changed` or targets when the lockfile is among the selected files:

```
$ umarell --only npm-lockfile
==> Running npm-lockfile

==> npm-lockfile: failed in 0.0s
package-lock.json:8: (foreign-host) node_modules/chart.js comes from https://cdn.example.com/chart.js-4.5.0.tgz: not the npm registry, nor a registry of the project's .npmrc
package-lock.json:13: (insecure-url) node_modules/left-pad does not come over a secure connection: http://registry.npmjs.org/left-pad/-/left-pad-1.3.0.tgz
package-lock.json:13: (no-integrity) node_modules/left-pad has no integrity hash
Lockfile offenses: 3

npm-lockfile  failed  0.0s
```

| Rule | Reports |
| --- | --- |
| `foreign-host` | a package from a host that is neither the npm registry nor a registry of the project's `.npmrc` |
| `insecure-url` | a package whose URL is not HTTPS, or a git package over `git://` or `git+http://` |
| `no-integrity` | a package without an integrity hash |
| `unsupported` | a lockfile with `lockfileVersion` 1. Write it again with npm 7 or later |
| `unreadable` | a file umarell cannot read as a lockfile |

It leaves out the project itself, its workspaces, local packages (`file:` and links) and the packages bundled inside another one, which npm does not download. It checks the ones in the project's own `bundleDependencies`. A git package passes when it comes over a secure connection such as `git+ssh://` or `git+https://`, from any host and without a hash.

The accepted hosts are `registry.npmjs.org` and those of the `registry=` and `@scope:registry=` lines in the project's `.npmrc`. Umarell compares the host alone, without the port and the path, and accepts the registry of a scope for every package. It replaces `${NAME}` with the environment variable and leaves out a comment after the value, as npm does. A line whose variable is not set adds no host.

Umarell does not read `~/.npmrc`, so name a private registry in the project's file. A package over plain HTTP fails even when `.npmrc` sets its registry.

## specs

Lists the Ruby files a change touches that have no spec file. It runs with `-m`, `--changed` or targets, and is skipped on a whole project:

```
$ umarell -m --only specs
==> Running specs

==> specs: advisory in 0.0s
app/models/post.rb: (no-spec) no spec file, expected spec/models/post_spec.rb
Source files without a spec: 1, advisory

specs  advisory  0.0s
```

It looks at the `.rb` files under `lib`, and under `app` when the project has that folder. The spec is looked for where `umarell mutations` looks: [Which specs it runs](specs.md#which-specs-it-runs) has the table. When there are several places, one spec is enough, and the message names the first.

It goes by file names alone. A file covered by a spec with another name is listed, and an empty spec file counts. [`umarell coverage`](specs.md#umarell-coverage) says which changed lines the specs ran.
