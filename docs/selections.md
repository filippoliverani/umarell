# Which files each run checks

`umarell` checks the whole project. `-m`, `--changed`, a file or several targets make it check a selection of files. The [table in the README](../README.md#usage) shows the command for each.

## Selecting the files

`-m` picks untracked files and files with staged or unstaged changes, so it works before and after `git add`, and in a pre-commit hook.

`--changed` adds the files your branch committed since it left the base. The base is `origin/HEAD`, else `origin/main`, else `main`. On a stacked branch, name the branch below yours with `--base`. `-m` and `--changed` do not go together.

`--base` without `--changed` does not choose the files. It names the base for `smells`, `escapes` and brakeman's comparison, and for trufflehog on a whole project.

When nothing changed since the ref you give to `--base`, umarell asks on standard error whether it is the branch yours started from. The run goes on, and its exit status stays the same.

## On a selection

With `-m`, `--changed`, a file or several targets, the tools get only the files they support. Five of them work on the whole project:

* bundler-audit runs when `Gemfile.lock` is among the selected files, and is skipped otherwise.
* npm-audit and `npm-lockfile` run when `package-lock.json` is among the selected files, and are skipped otherwise.
* brakeman scans the whole application and lists, one per line, the warnings in the selected files and those the change causes in other files. [The rules](#what-brakeman-lists-for-a-selection) are below.
* qlty checks the whole project against its limits, because a change has to leave the project within them.

jscpd runs when a selected file is a template or a stylesheet. It then scans the whole project, to find the other copy of a block, and lists only the new duplicated blocks in the selected files. [Configuration](configuration.md#jscpd) has the details.

A selection too large for one command line fails the tool with `too many files for one command, select fewer`.

When the change only deletes files, `-m` and `--changed` still run: brakeman and qlty check what the deletion leaves, and the tools that work on files are skipped. `escapes` still runs when the deleted files include `.umarell.yml`.

### What brakeman lists for a selection

* The warnings located in the selected files, and those in a view when brakeman reports that a selected file renders it.
* The warnings in other files that the base does not have. A change causes these elsewhere, for example through a `before_action` in `ApplicationController` or an entry removed from `config/brakeman.ignore`.

To find the second kind umarell scans the base too, with the ignore file the base has, and only when the application has a warning outside the selected files. If there is such a warning and no base, umarell compares nothing and does not fail on it: `--verbose` prints how many warnings it left out. With `--strict` brakeman fails instead.

Umarell keeps the scan of the base in `umarell/brakeman` under `$XDG_CACHE_HOME` or `~/.cache`, so the next run does not scan the same base again. [Configuration](configuration.md#brakeman) says when it scans again.

A file brakeman cannot parse fails the run, selected or not. `umarell --only brakeman` prints the full report, with every warning.

## On the whole project

* trufflehog scans the files changed since the base, and leaves out the rest of the tree and its history.
* shellcheck, hadolint and biome check only the files git tracks.
* herb-lint gets the project folder and finds the templates itself. It is skipped when git tracks no template it would lint.
* `cassettes` checks every cassette git does not ignore, tracked or not.
* `smells`, `escapes` and jscpd are skipped, because they compare the files you select with the base. `specs` is skipped too: it lists only selected files.

## Without a network connection

Whenever bundler-audit runs, it first updates its advisory database from GitHub. When the update fails, for example without a network connection, the run fails too. npm-audit asks the npm registry, so it also fails without a connection.
