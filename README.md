# Umarell

[![CI](https://github.com/filippoliverani/umarell/actions/workflows/ci.yml/badge.svg)](https://github.com/filippoliverani/umarell/actions/workflows/ci.yml)
[![Gem Version](https://img.shields.io/gem/v/umarell)](https://rubygems.org/gems/umarell)

Umarell is an all in one Ruby static code analyzer.
It gives you (*unwanted?*) advice on your code just like an [old Italian man watching a construction site](https://en.wikipedia.org/wiki/Umarell).

Website: [umarell.filippoliverani.com](https://umarell.filippoliverani.com)

![Umarell](https://raw.githubusercontent.com/filippoliverani/umarell/main/assets/umarell.jpg?raw=true "Umarell")

## Why

One command and one dependency run [five analyzers](#tools-included) on a Ruby or Rails project. They look for vulnerable gems, security holes, style offenses in Ruby and ERB, and code smells. Each tool keeps its own configuration, and the exit status tells you whether any of them failed.

The same command runs more checks:

* When you install the [external tools](#external-tools), it looks for leaked secrets and checks JavaScript, CSS, shell scripts, Dockerfiles, GitHub workflows and code quality limits.
* [Two checks of its own](#umarells-own-checks) need nothing installed: `cassettes` looks for credentials recorded in VCR cassettes, and `escapes` lists the suppressions a change adds.

Two [subcommands](#subcommands) check the specs: `umarell coverage` finds changed lines no spec ran, and `umarell mutations` finds changes no spec notices. Both work with RSpec and with minitest.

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

If the project used an earlier version, read [Upgrading](#upgrading) first: a run that passed can fail.

## Requirements

* MRI 3.3+
* git, for `-m`, `--changed`, the subcommands, trufflehog, shellcheck, hadolint, biome, `smells`, `cassettes`, `escapes`, brakeman's comparison with the base and the advisory database bundler-audit downloads
* bundler-audit needs a `Gemfile.lock`, and a run on the whole project fails without one.
* for the [external tools](#external-tools), their binaries
* biome 2.3.0 or newer, and 2.4.0 or newer to check SCSS files
* a `.qlty/qlty.toml` in the project, for `smells` and `qlty`

Every external binary is optional. Umarell skips a tool whose binary is missing and prints the link to its install page.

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

Add `-a` to let rubocop, erb_lint and biome fix what they can. Without it, umarell never rewrites your files. With it, rubocop and biome apply only the corrections they consider safe. Add `--verbose` as well to see what rubocop corrected.

### Sample output

```
$ umarell -m
==> Running 15 tools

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
smells         skipped  no .qlty/qlty.toml
qlty           skipped  no limit set in .umarell.yml
cassettes      skipped  no cassettes
escapes        passed   0.1s
==> 2 failed, 3 passed, 10 skipped in 1.6s
```

A tool that failed, and an advisory tool with findings, gets a line that starts with `==>` and names its state, then its output. A tool that passed appears only in the summary, as a skipped one does. The summary has one row per tool: its name, its state, then the seconds it took or the reason it was skipped. A run of several tools ends with the totals and the seconds of the whole run.

* `--verbose` prints the output of passing tools too.
* `-q` also leaves out the `Running` line. It does not go together with `--verbose`.

The tools run at the same time, so the run takes about as long as its slowest tool. Each one prints when it and those before it have finished. With `-a` they run one after another.

On a terminal, every format but `json` adds two things that umarell leaves out of a pipe or a file, and when `TERM` is `dumb`:

* The last line names the tools it is still waiting for, such as `waiting for brakeman, smells`. The line is gone when the run is done.
* Colours show the state: red for failed, yellow for advisory, green for passed, dim for skipped. `NO_COLOR` turns them off. `FORCE_COLOR=1` turns them on anywhere, for a CI log that renders colours, unless `NO_COLOR` is set.

### Output formats

`--format` takes `text`, the default, or one of these:

* `json` prints [one JSON document](docs/json-output.md), for a script or a coding agent.
* `github` prints [GitHub annotations](docs/github-annotations.md), which show on the pull request's diff.
* `compact` prints one line per finding.

A `compact` line reads `file:line: (rule) message`, under the line of its tool. A bundler-audit or `cassettes` finding has no line number, and neither has a Qlty limit in `escapes`, so the line reads `file: (rule) message`. A `qlty` finding has no file either, so its line starts with the rule. For the run in [Sample output](#sample-output):

```
==> rubocop: failed in 1.5s
app/models/post.rb:11: (Style/Sample) Use `sample` instead of `shuffle.first`.

==> reek: failed in 1.0s
app/models/post.rb:11: (ControlParameter) Post#byline is controlled by argument 'anonymous'
```

The opening line and the summary are those of a text run. `-q` and `--verbose` change nothing in this format.

### Which files each run checks

`-m` picks untracked files and files with staged or unstaged changes, so it works before and after `git add`, and in a pre-commit hook.

`--changed` adds the files your branch committed since it left the base. The base is `origin/HEAD`, else `origin/main`, else `main`. On a stacked branch, name the branch below yours with `--base`. `-m` and `--changed` do not go together.

`--base` without `--changed` does not choose the files. It names the base for `smells`, `escapes` and brakeman's comparison, and for trufflehog on a whole project.

With `-m`, `--changed`, a file or several targets, the tools get only the files they support. Three of them work on the whole project:

* bundler-audit runs when `Gemfile.lock` is among the selected files, and is skipped otherwise.
* brakeman scans the whole application and lists, one per line, the warnings in the selected files and those the change causes in other files. [What brakeman lists for a selection](#what-brakeman-lists-for-a-selection) has the rules.
* qlty checks the whole project against its limits, because a change has to leave the project within them.

When the change only deletes files, `-m` and `--changed` still run: brakeman and qlty check what the deletion leaves, and the tools that work on files are skipped. `escapes` still runs when the deleted files include `.umarell.yml`.

Whenever bundler-audit runs, it first updates its advisory database from GitHub. When the update fails, for example without a network connection, the run fails too.

On a whole project:

* trufflehog scans the files changed since the base, and leaves out the rest of the tree and its history.
* shellcheck, hadolint and biome check only the files git tracks.
* `cassettes` checks every cassette git does not ignore, tracked or not.
* `smells` and `escapes` are skipped, because they compare the files you select with the base.

#### What brakeman lists for a selection

* The warnings located in the selected files, and those in a view when brakeman reports that a selected file renders it.
* The warnings in other files that the base does not have. A change causes these elsewhere, for example through a `before_action` in `ApplicationController` or an entry removed from `config/brakeman.ignore`.

To find the second kind umarell scans the base too, with the ignore file the base has, and only when the application has a warning outside the selected files. If there is such a warning and no base, umarell compares nothing and does not fail on it: `--verbose` prints how many warnings it left out. With `--strict` brakeman fails instead.

A file brakeman cannot parse fails the run, selected or not. `umarell --only brakeman` prints the full report, with every warning.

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
    shellcheck, hadolint, actionlint, zizmor, biome, smells
    qlty, cassettes, escapes

Commands, each with its own --help:
    umarell coverage     Fail when no spec ran a changed line
    umarell mutations    List the changes no spec notices
```

### Exit status

* `0`: no tool failed. Also when `-m`, `--changed` or the targets hold no files and the change deleted none: no tool runs then.
* `1`: a tool reported offenses or failed, or umarell stopped before any tool started. It stops on an invalid option, an unknown tool name, options that do not go together, a target that does not exist, a `--base` git does not know, a mistake in [`.umarell.yml`](docs/configuration.md#umarellyml), and `-m` or `--changed` outside a git repository.
* `130`: you stopped the run with ctrl-c.

A skipped tool does not fail the run, and neither does an advisory one: `smells` and `escapes` print what they found and leave the exit status alone, and so does `cassettes` unless [`.umarell.yml`](docs/configuration.md#umarellyml) says otherwise. With `--strict`, a tool that cannot run, because its binary, the git repository or the base is missing, fails instead of being skipped. A tool with nothing to check is still skipped.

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
| [smells](https://github.com/qltysh/qlty), run with `qlty` and `reek`, advisory | smells the selected files have now and lacked at the base | `.qlty/qlty.toml` and `.reek.yml` | [qlty](https://github.com/qltysh/qlty#installation) |
| [qlty](https://github.com/qltysh/qlty) | smells, debt and complexity above the project's limits | `.qlty/qlty.toml`, and the limits in [`.umarell.yml`](docs/configuration.md#umarellyml) | [qlty](https://github.com/qltysh/qlty#installation) |

To confirm that a secret is live, trufflehog sends it to the service it belongs to. Umarell reports the secrets the service confirmed and those trufflehog could not check because of an error. It does not report the others. For each secret it prints the detector, the file and the line, never the secret, so a CI log does not hold it.

### Umarell's own checks

These need nothing installed. Both are advisory, and `cassettes` can be set to fail the run. [Umarell's own checks](docs/checks.md) lists what each one reports.

| Check | Looks for | Configuration file |
| --- | --- | --- |
| `cassettes` | credentials, cookies and failed recordings in VCR cassettes | `cassettes.advisory` in [`.umarell.yml`](docs/configuration.md#umarellyml) |
| `escapes` | suppressions the selected files add since the base | none |

## Subcommands

Both subcommands check the change since the base, committed or not:

* [`umarell coverage`](docs/specs.md#umarell-coverage) reads the project's SimpleCov report and fails when no spec ran a changed line.
* [`umarell mutations`](docs/specs.md#umarell-mutations) undoes one change at a time in a copy of the project, runs the specs, and lists the changes no spec notices.

Each needs some setup in the project first, which [Checking the specs](docs/specs.md) describes. To analyze a folder named `coverage` or `mutations`, write `umarell ./coverage`.

## Configuration

Each tool reads its own file, named in the [tables above](#tools-included). Umarell brings its own configuration for RuboCop when the project has none, and for reek when a Rails application has none. Without a Biome configuration, biome reads Tailwind 4 syntax and leaves `vendor/` out: [Biome](docs/configuration.md#biome) has the details.

An optional `.umarell.yml` holds umarell's settings: the `qlty` limits, whether `cassettes` can fail the run, the erb_lint cache, the report `umarell coverage` reads and the settings of `umarell mutations`. [Configuration](docs/configuration.md) lists every key.

## CI

With GitHub Actions, add these steps after the checkout:

```yaml
- uses: ruby/setup-ruby@v1
  with:
    bundler-cache: true
- run: bundle exec umarell
```

`bundler-cache: true` installs the gems into `vendor/bundle` inside the project. Umarell leaves that folder out of what rubocop, reek and erb_lint analyze, and brakeman skips `vendor` by itself, so there is nothing to exclude. A `glob` in `.erb_lint.yml` still decides which templates erb_lint reads. While `vendor/bundle` exists, those three tools also skip hidden files and folders at the top of the project, such as `.irbrc`.

bundler-audit reads the `Gemfile.lock`, whether you commit it or setup-ruby generates it.

An external tool that is missing on the runner is skipped, and the job stays green. Install the binaries in an earlier step and add `--strict`, so that a missing one fails the job:

```yaml
- run: bundle exec umarell --strict
```

`--strict` also fails the tools that compare with the base when git cannot find it. Give `actions/checkout` a `fetch-depth: 0` to fetch the whole history.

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

## Use with coding agents

Paste this paragraph into the project's `AGENTS.md`:

```
Before finishing a change, run `bundle exec umarell -m --format json`. Exit status 0 means no analyzer failed; otherwise fix each entry of `offenses` (`file`, `line`, `rule`, `message`), or what a failed tool's `output` says, and run it again.
```

`--format json` prints one JSON document with each tool's status and offenses. [JSON output](docs/json-output.md) describes it, and has a Claude Code hook that runs umarell after every edit.

## Upgrading

The [changelog](CHANGELOG.md) lists every breaking change. The main ones are below. To leave a tool out, name it: `umarell --except trufflehog,shellcheck`.

From 4.x to 5.0.0:

* Under a selection of files, brakeman also fails on the warnings the change causes in other files.
* `-m` and `--changed` run the tools when the change only deletes files.
* `umarell mutations` runs in a project with minitest tests.
* A project without a RuboCop configuration is also checked with rubocop-minitest.
* zizmor also audits `.github/dependabot.yml` and the composite actions.
* Brakeman takes its confidence level from `config/brakeman.yml` when the file sets one.
* erb_lint follows the `glob` of `.erb_lint.yml`.
* biome runs when it is installed, also in a project that lints with ESLint or Stylelint, and its errors fail the run. With `--strict` a missing `biome` binary fails the run too, when git tracks a file biome checks: install it or add `--except biome`.

From 3.x to 4.0.0:

* A tool that passed prints nothing unless you add `--verbose`, and the summary is a table.
* `umarell coverage` fails on a stale report.
* With `-m`, `--changed`, a file or several targets, brakeman, qlty and bundler-audit can run too. [Which files each run checks](#which-files-each-run-checks) says when.

From 2.x to 3.0.0:

* Seven more tools run, so a project that passed may see new failures.

## Changelog

See [CHANGELOG.md](CHANGELOG.md).

## Security

[SECURITY.md](SECURITY.md) says how to report a vulnerability privately.

## License

[MIT](LICENSE.txt)
