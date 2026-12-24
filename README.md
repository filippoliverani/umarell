# Umarell

[![CI](https://github.com/filippoliverani/umarell/actions/workflows/ci.yml/badge.svg)](https://github.com/filippoliverani/umarell/actions/workflows/ci.yml)
[![Gem Version](https://img.shields.io/gem/v/umarell)](https://rubygems.org/gems/umarell)

Umarell is an all in one Ruby static code analyzer.
It gives you (*unwanted?*) advice on your code just like an [old Italian man watching a construction site](https://en.wikipedia.org/wiki/Umarell).

![Umarell](https://raw.githubusercontent.com/filippoliverani/umarell/main/assets/umarell.jpg?raw=true "Umarell")

## Why

One command and one dependency run [five analyzers](#tools-included) on a Ruby project. They look for vulnerable gems, security holes, style offenses in Ruby and ERB, and code smells. Each tool keeps its own configuration, and the exit status tells you whether any of them complained.

## Requirements

* MRI 3.3+
* git, for `-m` and for the advisory database bundler-audit downloads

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

Upgrading from 1.x? Version 2.0.0 changes the exit status, stops fixing files by default and drops fasterer. The [changelog](CHANGELOG.md) lists every breaking change.

## Usage

Run `umarell` in the project's root directory, or give it a target:

| Command | Analyzes |
| --- | --- |
| `umarell` | the project in the current directory |
| `umarell /path/to/ruby-application` | another directory |
| `umarell app/models/post.rb` | one file |
| `umarell -m` | only modified, staged and untracked files |
| `umarell -m lib` | only modified, staged and untracked files under `lib` |

Add `-a` to let rubocop and erb_lint fix what they can. Without it, umarell never rewrites your files. With it, rubocop applies only the corrections it considers safe.

Umarell takes one target. If you pass several, it analyzes the last one and ignores the rest.

`-m` needs a git repository. It picks untracked files and files with staged or unstaged changes, so it works before and after `git add`, and in a pre-commit hook.

With `-m` or a file target, umarell skips bundler-audit and brakeman, because they analyze whole projects. The other tools get only the files they support.

On a whole project, bundler-audit first updates its advisory database from GitHub. When the update fails, for example without a network connection, the run fails too.

### Sample output

```
$ umarell -m
~~~~~~~ [Umarell] bundler-audit: skipped (runs only on the whole project)
~~~~~~~ [Umarell] brakeman: skipped (runs only on the whole project)
~~~~~~~ [Umarell] Running rubocop
Inspecting 1 file
C

Offenses:

app/models/post.rb:11:55: C: [Correctable] Style/Sample: Use sample instead of shuffle.first.
    "#{@author.nil? ? 'Anonymous' : @author}, #{@tags.shuffle.first}"
                                                      ^^^^^^^^^^^^^

1 file inspected, 1 offense detected, 1 offense autocorrectable
~~~~~~~ [Umarell] rubocop run complete
~~~~~~~ [Umarell] erb_lint: skipped (no supported files)
~~~~~~~ [Umarell] Running reek
app/models/post.rb -- 1 warning:
  [11]:NilCheck: Post#byline performs a nil-check [https://github.com/troessner/reek/blob/v6.6.0/docs/Nil-Check.md]
~~~~~~~ [Umarell] reek run complete
~~~~~~~ [Umarell] bundler-audit: skipped (runs only on the whole project)
~~~~~~~ [Umarell] brakeman: skipped (runs only on the whole project)
~~~~~~~ [Umarell] rubocop: failed
~~~~~~~ [Umarell] erb_lint: skipped (no supported files)
~~~~~~~ [Umarell] reek: failed
```

Umarell colours its own lines only on a terminal, and never when `NO_COLOR` is set.

### Options

```
Usage: umarell [options] [target]

-a, --autofix    Autofix violations (if supported)
-m, --modified   Run on modified files
-q, --quiet      Print only failing tools and the summary
-f, --format FORMAT   Output format: text (default) or json
-v, --version    Show version
-h, --help       Show the options
```

### Exit status

* `0`: no tool failed, or `-m` found no modified files.
* `1`: a tool reported offenses, failed, or is not installed. Also an invalid option, or `-m` outside a git repository.

A skipped tool does not fail the run. Brakeman is skipped on a project without an `app` folder. bundler-audit needs a `Gemfile.lock`, and the run fails without one.

## Tools included

Umarell runs these tools, in this order. Run it from the project's root directory and each tool reads its usual file there. Umarell adds a configuration only for RuboCop, and only [when it finds none](#configuration).

| Tool | Looks for | Configuration file |
| --- | --- | --- |
| [bundler-audit](https://github.com/rubysec/bundler-audit) | vulnerable gems | `.bundler-audit.yml` |
| [brakeman](https://github.com/presidentbeef/brakeman) | security holes in Rails applications | `config/brakeman.yml` and `config/brakeman.ignore` |
| [rubocop](https://github.com/rubocop/rubocop) | style offenses in Ruby | `.rubocop.yml` |
| [erb-lint](https://github.com/Shopify/erb-lint), run as `erb_lint` | style offenses in ERB | `.erb_lint.yml` |
| [reek](https://github.com/troessner/reek) | code smells | `.reek.yml` |

## Configuration

The [table above](#tools-included) names each tool's file. RuboCop and erb_lint need a few more words:

* **RuboCop without a configuration.** When RuboCop finds none in the project or in your home folder, umarell gives it [its own](config/ruby/rubocop/config.yml). A `.rubocop.yml` in a subfolder still applies to that subfolder, and a `--config` in a `.rubocop` options file still wins. It loads rubocop-performance, rubocop-rake, rubocop-rspec, rubocop-factory_bot and rubocop-capybara, plus rubocop-rails and rubocop-rspec_rails when the project has an `app` folder. It enables new cops and wants a rescued exception to be named `error`.
* **RuboCop with your configuration.** Name the plugins you want under `plugins:`. Umarell installs all seven.
* **erb_lint's `glob`.** With `-m` or a file target, umarell picks the files with erb_lint's default glob and ignores a `glob` set in `.erb_lint.yml`.

## CI

With GitHub Actions, add these steps after the checkout:

```yaml
- uses: ruby/setup-ruby@v1
  with:
    bundler-cache: true
- run: bundle exec umarell
```

`bundler-cache: true` installs the gems into `vendor/bundle` inside the project. Umarell leaves that folder out of what rubocop, reek and erb_lint analyze, and brakeman skips `vendor` by itself, so there is nothing to exclude. While `vendor/bundle` exists, those three tools also skip hidden files and folders at the top of the project, such as `.irbrc`.

bundler-audit reads the `Gemfile.lock`, whether you commit it or setup-ruby generates it.

## Use with coding agents

`--format json` prints one JSON document on one line. For the run in [Sample output](#sample-output) it holds this, wrapped here for reading:

```json
{
  "version": "2.0.0",
  "tools": [
    { "name": "bundler-audit", "status": "skipped" },
    { "name": "brakeman", "status": "skipped" },
    { "name": "rubocop", "status": "failed" },
    { "name": "erb_lint", "status": "skipped" },
    { "name": "reek", "status": "failed" }
  ],
  "offenses": [
    { "tool": "rubocop", "file": "app/models/post.rb", "line": 11, "rule": "Style/Sample", "message": "Use `sample` instead of `shuffle.first`." },
    { "tool": "reek", "file": "app/models/post.rb", "line": 11, "rule": "NilCheck", "message": "Post#byline performs a nil-check" }
  ]
}
```

* `status` is `passed`, `failed` or `skipped`.
* A failed tool with no offense to list has an `output` field with what it printed. When the project has no `Gemfile.lock`, bundler-audit prints nothing, so its `output` is `exited with status 1 and printed nothing`. `bundler-audit check` shows the reason.
* An invalid option, or `-m` outside a git repository, prints its message to standard error and no document.
* bundler-audit's offenses have `Gemfile.lock` as `file` and `null` as `line`.
* With a directory target (`umarell some/app --format json`), brakeman's `file` is relative to that directory and the paths from rubocop, erb_lint and reek are relative to the current directory.
* When `-m` finds no modified files, umarell exits 0 and the document has empty lists: `{"version":"2.0.0","tools":[],"offenses":[]}`.

Paste this line into the project's `AGENTS.md`:

```
Before finishing a change, run `bundle exec umarell -m --format json`. Exit status 0 means no analyzer failed; otherwise fix each entry of `offenses` (`file`, `line`, `rule`, `message`), or what a failed tool's `output` says, and run it again.
```

Or run umarell after every edit with a Claude Code hook in `.claude/settings.json`:

```json
{
  "hooks": {
    "PostToolUse": [
      {
        "matcher": "Edit|Write",
        "hooks": [
          { "type": "command", "command": "bundle exec umarell -m -q 1>&2 || exit 2" }
        ]
      }
    ]
  }
}
```

Exit status 2 is what makes Claude Code show the output to Claude.

## Changelog

See [CHANGELOG.md](CHANGELOG.md).

## Security

[SECURITY.md](SECURITY.md) says how to report a vulnerability privately.

## License

[MIT](LICENSE.txt)
