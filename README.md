# Umarell

[![CI](https://github.com/filippoliverani/umarell/actions/workflows/ci.yml/badge.svg)](https://github.com/filippoliverani/umarell/actions/workflows/ci.yml)
[![Gem Version](https://img.shields.io/gem/v/umarell)](https://rubygems.org/gems/umarell)

Umarell is an all-in-one quality gate for the Ruby or Rails code a coding agent, or you, changed. One command runs up to twenty checks, and its exit status says whether one of them failed.

It gives you (*unwanted?*) advice on your code just like an [old Italian man watching a construction site](https://en.wikipedia.org/wiki/Umarell).

Website: [umarell.filippoliverani.com](https://umarell.filippoliverani.com)

![Umarell](https://raw.githubusercontent.com/filippoliverani/umarell/main/assets/umarell.jpg?raw=true "Umarell")

## Why

A coding agent hands a change back and says it is done. `umarell -m` checks the files it changed with the linters and scanners you would otherwise set up one by one, and exits 1 when one of them fails. Two [subcommands](#subcommands) then check the change against your specs, with RSpec or minitest.

| What it finds in a change | Command | On a finding |
| --- | --- | --- |
| style offenses, code smells, security holes, leaked secrets, and vulnerable packages when a lockfile changed | `umarell -m` | fails |
| a finding silenced instead of fixed, such as a new `rubocop:disable` comment | `umarell -m`, in `escapes` | lists it, or fails if you [set it to](docs/configuration.md#umarellyml) |
| a changed Ruby file without a spec file | `umarell -m`, in `specs` | lists it |
| a changed line no spec ran | `umarell coverage` | fails |
| a change you can undo and the specs still pass | `umarell mutations` | lists it |

The gate has a limit: `umarell` never runs your specs, so exit status 0 says that no check failed, and the code can still be wrong. Run the specs too.

[Five analyzers](#tools-included) come with the gem, and [four checks](#umarells-own-checks) are umarell's own. The [other eleven](#external-tools), such as trufflehog for secrets, run when you have installed their binaries. Each tool keeps its own configuration.

## Installation

Add umarell to the project's `Gemfile`:

```ruby
gem 'umarell', require: false, group: %i[development test]
```

Then run it through Bundler from the project's root directory:

```sh
bundle install
bundle exec umarell
```

Or install it globally and run `umarell`:

```sh
gem install umarell
```

Both check the whole project. After a change, add `-m` to check only the files you have not committed yet.

If the project used an earlier version, read [Upgrading](#upgrading) first: a run that passed can fail.

## Sample output

```
$ umarell -m
==> Running 20 tools

==> rubocop: failed in 1.5s
Inspecting 1 file
C

Offenses:

app/models/post.rb:11:52: C: [Correctable] Style/Sample: Use sample instead of shuffle.first.
    "#{anonymous ? 'Anonymous' : @author}, #{@tags.shuffle.first}"
                                                   ^^^^^^^^^^^^^

1 file inspected, 1 offense detected, 1 offense autocorrectable

==> reek: failed in 1.0s
app/models/post.rb -- 1 warning:
  [11]:ControlParameter: Post#byline is controlled by argument 'anonymous' [https://github.com/troessner/reek/blob/v6.6.0/docs/Control-Parameter.md]

bundler-audit  skipped  Gemfile.lock is not among the selected files
brakeman       passed   0.4s
rubocop        failed   1.5s
erb_lint       skipped  no supported files
reek           failed   1.0s
trufflehog     passed   0.9s
shellcheck     skipped  no supported files
hadolint       skipped  no supported files
actionlint     skipped  no supported files
zizmor         skipped  no supported files
biome          skipped  no supported files
herb-lint      skipped  no supported files
npm-audit      skipped  no package-lock.json
smells         skipped  no .qlty/qlty.toml
qlty           skipped  no limit set in .umarell.yml
jscpd          skipped  no supported files
cassettes      skipped  no cassettes
escapes        passed   0.1s
npm-lockfile   skipped  no package-lock.json
specs          passed   0.0s
==> 2 failed, 4 passed, 14 skipped in 1.6s
```

A tool that failed, and an advisory tool with findings, gets a line that starts with `==>` and names its state, then its output. A tool that passed appears only in the summary, as a skipped one does. The summary has one row per tool: its name, its state, then the seconds it took or the reason it was skipped. A run of several tools ends with the totals and the seconds of the whole run.

## Requirements

* MRI 3.3+
* git, for `-m`, `--changed`, the subcommands, trufflehog, shellcheck, hadolint, biome, herb-lint, jscpd, `smells`, `cassettes`, `escapes`, brakeman's comparison with the base and the advisory database bundler-audit downloads
* bundler-audit needs a `Gemfile.lock`, and a run on the whole project fails without one.
* for the [external tools](#external-tools), their binaries
* biome 2.3.0 or newer, and 2.4.0 or newer to check SCSS files
* jscpd 5.5.0 or newer
* `npm`, for `npm-audit`
* a `.qlty/qlty.toml` in the project, for `smells` and `qlty`
* a network connection, for bundler-audit and `npm-audit`

Every external binary is optional. Umarell skips a tool whose binary is missing and prints the link to its install page. Umarell looks for biome, herb-lint and jscpd in the project's `node_modules/.bin` first, then on the `PATH`.

## Use with coding agents

Paste this paragraph into the project's `AGENTS.md`:

```
Before finishing a change, run `bundle exec umarell -m --format json`. Exit status 0 means no analyzer failed; otherwise fix each entry of `offenses` (`file`, `line`, `rule`, `message`), or what a failed tool's `output` says, and run it again. Do not clear an offense by adding a suppression: `escapes` lists it in `offenses` with `"tool": "escapes"`. After the specs ran, run `bundle exec umarell coverage --format json` and cover the lines it lists. Before review, run `bundle exec umarell mutations` and read the changes it lists as survived.
```

The two subcommands need some setup, which [Checking the specs](docs/specs.md) describes. Leave their sentences out until the project has it.

`--format json` prints one JSON document with each tool's status and offenses, which [JSON output](docs/json-output.md) describes.

An agent can skip that paragraph. A [Claude Code hook](docs/json-output.md#claude-code-hook) runs umarell after every edit, and shows Claude the output when a check fails.

By default `escapes` lists a new suppression and lets the run pass. To make it fail the run, for the suppressions you add yourself too, write this in [`.umarell.yml`](docs/configuration.md#umarellyml):

```yaml
escapes:
  advisory: false
```

To check the whole branch before the merge, run umarell on the pull request in [CI](#ci).

## CI

With GitHub Actions, add these steps after the checkout:

```yaml
- uses: ruby/setup-ruby@v1
  with:
    bundler-cache: true
- run: bundle exec umarell
```

`bundler-cache: true` installs the gems into `vendor/bundle` inside the project. Umarell leaves that folder out of what rubocop, reek and erb_lint analyze, and brakeman skips `vendor` by itself, so there is nothing to exclude. A `glob` in `.erb_lint.yml` still decides which templates erb_lint reads. Umarell also leaves `tmp/mutants`, where `umarell mutations` keeps its copies, out of what the three analyze. While `vendor/bundle` or `tmp/mutants` exists, those three tools also skip hidden folders at the top of the project. Hidden files there, such as `.irbrc`, are still read.

bundler-audit reads the `Gemfile.lock`, whether you commit it or setup-ruby generates it.

This run checks the whole project. It skips `escapes`, `specs`, `smells` and jscpd, which look only at a change. To check what a pull request changed, fetch the history and name its base:

```yaml
- uses: actions/checkout@v7
  with:
    fetch-depth: 0
- uses: ruby/setup-ruby@v1
  with:
    bundler-cache: true
- if: github.event_name == 'pull_request'
  run: bundle exec umarell --changed --base "origin/$GITHUB_BASE_REF"
```

The step has an `if` because GitHub does not set `GITHUB_BASE_REF` on a push.

An external tool that is missing on the runner is skipped, and the job stays green. Install the binaries in an earlier step and add `--strict`, so that a missing one fails the job:

```yaml
- run: bundle exec umarell --strict
```

`--strict` also fails the tools that compare with the base when git cannot find it, such as trufflehog after a checkout without `fetch-depth: 0`. Without `--strict` they are skipped.

To see each finding on the pull request's diff, add `--format github`:

```yaml
- run: bundle exec umarell --strict --format github
```

[GitHub annotations](docs/github-annotations.md) describes what it prints.

For one job per tool, name the tool in each:

```yaml
strategy:
  matrix:
    tool: [rubocop, reek, brakeman]
steps:
  - uses: actions/checkout@v7
  - uses: ruby/setup-ruby@v1
    with:
      bundler-cache: true
  - run: bundle exec umarell --strict --only ${{ matrix.tool }}
```

## Usage

Run `umarell` in the project's root directory, or give it one or more targets:

| Command | Analyzes |
| --- | --- |
| `umarell` | the project in the current directory |
| `umarell -m` | only modified, staged and untracked files |
| `umarell -m lib` | only modified, staged and untracked files under `lib` |
| `umarell --changed` | the files changed since the default branch, committed or not |
| `umarell --changed lib` | the files changed since the default branch, under `lib` |
| `umarell --changed --base origin/parent` | the files changed since another branch |
| `umarell app/models/post.rb` | one file |
| `umarell a.rb b.rb lib` | two files and every file under `lib`, hidden ones left out |
| `umarell /path/to/ruby-application` | the project in another folder |
| `umarell --only rubocop,reek` | the project, with these tools only |
| `umarell --except reek` | the project, with every other tool |
| `umarell --strict` | the project, and fails when an external tool cannot run |

A single folder counts as a project of its own, so `umarell lib` makes bundler-audit look for `lib/Gemfile.lock` and fail. To check the code in one folder, name the tools too: `umarell --only rubocop,reek lib`.

`--only` and `--except` take the tool names that `umarell --help` lists, separated by commas. They do not go together.

Add `-a` to let rubocop, erb_lint, biome and herb-lint fix what they can. Without it, umarell never rewrites your files. With it, rubocop, biome and herb-lint apply only the corrections they consider safe. Add `--verbose` as well to see what rubocop corrected.

### What a run prints

A run prints what [Sample output](#sample-output) shows. Two options change how much:

* `--verbose` prints the output of passing tools too.
* `-q` leaves out the opening `Running` line. It does not go together with `--verbose`.

The tools run at the same time, so the run takes about as long as its slowest tool. Each one prints when it and those before it have finished. With `-a` they run one after another.

On a terminal, every format but `json` adds two things that umarell leaves out of a pipe or a file, and when `TERM` is `dumb`:

* The last line names the tools it is still waiting for, such as `waiting for brakeman, smells`. The line is gone when the run is done.
* Colours show the state: red for failed, yellow for advisory, green for passed, dim for skipped. `NO_COLOR` turns them off. `FORCE_COLOR=1` turns them on anywhere, for a CI log that renders colours, unless `NO_COLOR` is set.

### Output formats

`--format` takes `text`, the default, or one of these:

* `json` prints [one JSON document](docs/json-output.md), for a script or a coding agent.
* `github` prints [GitHub annotations](docs/github-annotations.md), which show on the pull request's diff.
* `compact` prints one line per finding.

A `compact` line reads `file:line: (rule) message`, under the line of its tool. A finding [without a line number](docs/json-output.md#offenses), such as one of bundler-audit, reads `file: (rule) message`. A `qlty` finding has no file either, so its line starts with the rule. For the run in [Sample output](#sample-output):

```
==> rubocop: failed in 1.5s
app/models/post.rb:11: (Style/Sample) Use `sample` instead of `shuffle.first`.

==> reek: failed in 1.0s
app/models/post.rb:11: (ControlParameter) Post#byline is controlled by argument 'anonymous'
```

The opening line and the summary are those of a text run. `-q` and `--verbose` change nothing in this format.

### Which files each run checks

Without an option, umarell checks the whole project. `-m` checks the files you have not committed yet, and `--changed` adds the ones your branch committed.

With either, brakeman and qlty still read the whole project, because a change can cause a problem in a file it does not touch. jscpd reads it too, to find the other copy of a block.

<a id="what-brakeman-lists-for-a-selection"></a>[Which files each run checks](docs/selections.md) says how umarell finds the base, and has the rules for each tool and for a change that only deletes files.

### Options

```
$ umarell --help
Usage: umarell [options] [target ...]

Options:
    -a, --autofix        Autofix violations (if supported)
    -m, --modified       Run on modified files
    -c, --changed        Run on the files changed since the base
        --base REF       Compare with REF instead of the default branch
        --only TOOLS     Run only these tools (comma separated)
        --except TOOLS   Run all but these tools (comma separated)
        --strict         Fail when an external tool is not installed
    -q, --quiet          Print only failing tools and the summary
        --verbose        Print the output of passing tools too
    -f, --format FORMAT  Output format: text (default), json, github or compact
    -v, --version        Show version
    -h, --help           Show this help

Tools:
    bundler-audit, brakeman, rubocop, erb_lint, reek, trufflehog
    shellcheck, hadolint, actionlint, zizmor, biome, herb-lint
    npm-audit, smells, qlty, jscpd, cassettes, escapes
    npm-lockfile, specs

Commands, each with its own --help:
    umarell coverage     Fail when no spec ran a changed line
    umarell mutations    List the changes no spec notices
```

### Exit status

* `0`: no tool failed. Also when `-m`, `--changed` or the targets hold no files and the change deleted none: no tool runs then.
* `1`: a tool reported offenses or failed, or umarell stopped before any tool started. It stops on an invalid option, an unknown tool name, options that do not go together, a target that does not exist, a `--base` git does not know, a mistake in [`.umarell.yml`](docs/configuration.md#umarellyml), and `-m` or `--changed` outside a git repository.
* `130`: you stopped the run with ctrl-c.

A skipped tool does not fail the run, and neither does an advisory one: `smells`, `specs` and jscpd print what they found and leave the exit status alone, and so do `cassettes` and `escapes` unless [`.umarell.yml`](docs/configuration.md#umarellyml) says otherwise. With `--strict`, a tool that cannot run, because its binary, the git repository or the base is missing, fails instead of being skipped, unless the binary is what is missing and `.umarell.yml` marks the tool as optional. A tool with nothing to check is still skipped.

An advisory tool fails the run when it cannot finish, for example because `.qlty/qlty.toml` is broken.

The subcommands have [their own statuses](docs/specs.md).

## Tools included

Umarell reports these tools in this order, first the gems that come with it, then the external ones, then its own checks. Run it from the project's root directory and each tool reads its usual file there.

| Tool | Looks for | Configuration file |
| --- | --- | --- |
| [bundler-audit](https://github.com/rubysec/bundler-audit) | vulnerable gems | `.bundler-audit.yml`, or `config/bundler-audit.yml` when that is the only one |
| [brakeman](https://github.com/presidentbeef/brakeman) | security holes in Rails applications | `config/brakeman.yml` and `config/brakeman.ignore` |
| [rubocop](https://github.com/rubocop/rubocop) | style offenses in Ruby | `.rubocop.yml` |
| [erb-lint](https://github.com/Shopify/erb-lint), run as `erb_lint` | style offenses in ERB | `.erb_lint.yml` |
| [reek](https://github.com/troessner/reek) | code smells | `.reek.yml` |

Brakeman is skipped on a project without an `app` folder.

### External tools

You install these yourself, and umarell runs each one whose binary it finds.

| Tool | Looks for | Configuration file | Install |
| --- | --- | --- | --- |
| [trufflehog](https://github.com/trufflesecurity/trufflehog) | secrets in the changed files | none | [trufflehog](https://github.com/trufflesecurity/trufflehog#floppy_disk-installation) |
| [shellcheck](https://github.com/koalaman/shellcheck) | mistakes in files with an `sh` or `bash` shebang | `.shellcheckrc` | [shellcheck](https://github.com/koalaman/shellcheck#installing) |
| [hadolint](https://github.com/hadolint/hadolint) | mistakes in the `Dockerfile*` files at the root of the project, `.dockerignore` ones left out | `.hadolint.yaml` | [hadolint](https://github.com/hadolint/hadolint#install) |
| [actionlint](https://github.com/rhysd/actionlint) | mistakes in GitHub workflows | `.github/actionlint.yaml` | [actionlint](https://github.com/rhysd/actionlint/blob/main/docs/install.md) |
| [zizmor](https://github.com/zizmorcore/zizmor) | security holes in GitHub workflows, `.github/dependabot.yml` and the composite actions under `.github/actions`, offline | `.github/zizmor.yml` | [zizmor](https://docs.zizmor.sh/installation/) |
| [biome](https://biomejs.dev) | mistakes in the JavaScript, TypeScript, CSS and SCSS files git tracks | `biome.json` | [biome](https://biomejs.dev/installation/install-biome/) |
| [herb-lint](https://herb-tools.dev/projects/linter) | mistakes in the HTML of ERB templates | `.herb.yml` | [herb-lint](https://herb-tools.dev/projects/linter) |
| [npm-audit](https://docs.npmjs.com/cli/commands/npm-audit), run as `npm audit` | known vulnerabilities in the npm packages of `package-lock.json`, development ones left out | `.npmrc` | [npm](https://docs.npmjs.com/downloading-and-installing-node-js-and-npm/) |
| [smells](https://github.com/qltysh/qlty), run with `qlty` and `reek`, advisory | smells the selected files have now and lacked at the base | `.qlty/qlty.toml` and `.reek.yml` | [qlty](https://github.com/qltysh/qlty#installation) |
| [qlty](https://github.com/qltysh/qlty) | smells, debt and complexity above the project's limits | `.qlty/qlty.toml`, and the limits in [`.umarell.yml`](docs/configuration.md#umarellyml) | [qlty](https://github.com/qltysh/qlty#installation) |
| [jscpd](https://jscpd.dev), advisory | duplicated ERB, HTML, CSS and SCSS blocks the selected files have now and the base lacks | `.jscpd.json`, or the `jscpd` key of `package.json` | [jscpd](https://jscpd.dev/start/installation) |

To confirm that a secret is live, trufflehog sends it to the service it belongs to. Umarell reports the secrets the service confirmed and those trufflehog could not check because of an error. It does not report the others. For each secret it prints the detector, the file and the line, never the secret, so a CI log does not hold it.

### Umarell's own checks

These four need nothing installed. `npm-lockfile` fails the run on a finding. The others are advisory, and `cassettes` and `escapes` can be set to fail the run. [Umarell's own checks](docs/checks.md) lists what each one reports.

| Check | Looks for | Configuration file |
| --- | --- | --- |
| `cassettes` | credentials, cookies and failed recordings in VCR cassettes | `cassettes.advisory` in [`.umarell.yml`](docs/configuration.md#umarellyml) |
| `escapes` | suppressions the selected files add since the base | `escapes.advisory` in [`.umarell.yml`](docs/configuration.md#umarellyml) |
| `npm-lockfile` | npm packages in `package-lock.json` from an unknown host, over plain HTTP or without an integrity hash | the registries in the project's `.npmrc` |
| `specs` | selected Ruby files under `app` and `lib` without a spec file | none |

## Subcommands

Both subcommands check the change since the base, committed or not:

* [`umarell coverage`](docs/specs.md#umarell-coverage) reads the project's SimpleCov report and fails when no spec ran a changed line.
* [`umarell mutations`](docs/specs.md#umarell-mutations) undoes one change at a time in a copy of the project, runs the specs, and lists the changes no spec notices.

Each needs some setup in the project first, which [Checking the specs](docs/specs.md) describes. To analyze a folder named `coverage` or `mutations`, write `umarell ./coverage`.

## Configuration

Each tool reads its own file, named in the [tables above](#tools-included). Where the project says nothing, umarell brings its own settings:

* a configuration for [RuboCop](docs/configuration.md#rubocop), and one for [reek](docs/configuration.md#reek)
* the confidence level of [brakeman](docs/configuration.md#brakeman)
* Tailwind 4 syntax for [biome](docs/configuration.md#biome), which also leaves `vendor/` out
* the formats, the smallest block and the ignored files of [jscpd](docs/configuration.md#jscpd)

An optional `.umarell.yml` holds umarell's settings: the `qlty` limits, whether `cassettes` and `escapes` can fail the run, which external tools are optional, extra flags for a tool, the erb_lint cache, the report `umarell coverage` reads and the settings of `umarell mutations`. [Configuration](docs/configuration.md) lists every key.

## Upgrading

The [changelog](CHANGELOG.md) lists the breaking changes of every version. A new major version can fail a run that passed, because it adds checks or makes one stricter.

Version 5.0.0 adds four tools that can fail the run. Biome, herb-lint and npm-audit run when you have installed them, and `npm-lockfile` needs nothing installed. It also adds two advisory ones, `specs` and jscpd. With `--strict`, a missing jscpd fails the run when a selected file is a template or a stylesheet. To leave a tool out, name it:

```sh
umarell --except biome,npm-audit
```

## Changelog

See [CHANGELOG.md](CHANGELOG.md).

## Security

[SECURITY.md](SECURITY.md) says how to report a vulnerability privately.

## License

[MIT](LICENSE.txt)
