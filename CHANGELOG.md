# Changelog

## [5.1.0] - unreleased

### Added

- `<tool>.optional: true` in `.umarell.yml` skips an external tool when its binary is not installed, or is too old, even with `--strict`. A new external tool no longer has to break `--strict` on a machine without it. Where the binary is installed the tool runs as usual.
- `<tool>.arguments` in `.umarell.yml` is a list of flags umarell adds to the tool's command, for what the tool's own configuration file cannot set, such as Brakeman's `--ensure-latest`. A flag that changes what the tool prints can leave umarell unable to read it. [Configuration](docs/configuration.md#umarellyml) lists the tools that take each key.

### Changed

- On a project with no `.reek.yml`, reek and `smells` accept `e` as a variable name, the name RuboCop's default wants for a rescued exception. A project without an `app` folder gets umarell's reek configuration for it. It kept reek's defaults.

### Fixed

- `cassettes` reports a credential header or URI parameter whose value holds anything beside the placeholder, such as `Bearer realsecret <FILTERED>`. It passed any value with a placeholder in it. `Basic`, `Bearer` or `Token` before the placeholder is still fine, and a cookie with several parts is reported until the whole header is filtered. With `cassettes.advisory: false` a run that passed can fail now.
- In a project with a `vendor/bundle` folder, rubocop, reek and erb_lint get the hidden files at the top of the project again, so RuboCop reads `.irbrc` and `.pryrc`. They were left out with the hidden folders, and a run that passed can fail now.
- rubocop, reek and erb_lint leave `tmp/mutants` out on a whole project. reek and erb_lint read every copy `umarell mutations` left there, which multiplied their findings by the number of workers.
- actionlint no longer fails on `uses: $/...`, the form zizmor's `self-repository` audit asks for. The two tools rejected each other's spelling.

## [5.0.0] - 2026-12-30

### Breaking

- `umarell mutations` runs in a project that keeps minitest tests in a `test` folder and has no `spec` folder: with `bin/rails test --fail-fast` in a Rails application and with `bundle exec minitest` elsewhere, or with `mutations.command`. Such a project was always skipped with `no specs to run the mutants against`, so a run that passed can fail now, when the tests fail in the sandbox before any mutation. A project with a `spec` folder is checked as before.
- A project without a RuboCop configuration is also analyzed with rubocop-minitest, which checks the files in a `test` folder and those named `*_test.rb`. A project with minitest tests can get new offenses there, so a run that passed can fail now: the test Bundler's gem template writes fails `Minitest/UselessAssertion`. A project with its own configuration is analyzed as before, and loads the cops by naming `rubocop-minitest` under `plugins:`. Requires rubocop-minitest 0.37 or newer, the first release that loads as a RuboCop plugin.
- With `-m`, `--changed`, a file or several targets, brakeman also lists the warnings in other files that the base does not have, and fails on them: what a selected file causes elsewhere, for example through a `before_action` in `ApplicationController` or an entry removed from `config/brakeman.ignore`. It scans the base only when the application has a warning outside the selected files, with the ignore file and the `config/brakeman.yml` the base has. The base is the one `smells` uses, with `-m` too. A run that passed can fail now. Without a base the warnings in other files are not compared and a line on standard error counts them, and with `--strict` brakeman fails.
- `-m` and `--changed` run the tools when the change only deletes files. Brakeman reports what the deletion causes in a Rails application, `qlty` checks the limits the project has, and the other tools are skipped, each with its reason. Such a change printed `no modified files` or `no changed files` and ran no tool, so a run that passed can fail now. In the JSON document `tools` then lists every tool where it was empty. With no file modified and none deleted, the line and the empty document are as before.
- Brakeman takes its confidence level from `:min_confidence:` in `config/brakeman.yml` when the file sets it. Umarell passed `-w2` over it. A project that sets 2 there gets the weak warnings too, so a run that passed can fail now. Without the setting nothing changes.
- zizmor also audits `.github/dependabot.yml` and the composite actions under `.github/actions`. It read only the workflows, so a run that passed can fail now. A project with a dependabot file and no workflow is no longer skipped.
- When the `biome` binary is installed, umarell runs `biome lint` on the JavaScript, TypeScript, CSS and SCSS files git tracks, also in a project that lints with ESLint or Stylelint. A Biome error fails the run, so a run that passed can fail now. In a project without a Biome configuration umarell has it read Tailwind 4 syntax and leaves `vendor/` out. With `--strict` a missing `biome` binary fails the run in a project where git tracks such files: install it, or leave the tool out with `--except biome`. Biome 2.3.0 is the oldest version that works, and SCSS needs 2.4.0. [Configuration](docs/configuration.md#biome) has the details.
- With `-m`, `--changed`, a file or several targets, erb_lint gets the selected files that match the `glob` of `.erb_lint.yml`. Umarell picked them with erb_lint's default pattern whatever the file said. A project whose `glob` names more than `*.html.erb` gets those files linted too, so a run that passed can fail now. Without a `glob` nothing changes.
- In a project with a `vendor/bundle` folder, erb_lint honors a `glob` in `.erb_lint.yml` that starts with a folder name, such as `app/views/**/*.erb`. It matched nothing there and the check passed. Those templates are linted now, so a run that passed can fail.
- When `herb-lint` is installed, in the project's `node_modules` or on the `PATH`, umarell runs it on the templates Herb's configuration selects. An offense at the project's `failLevel`, `error` by default, fails the run, so a run that passed can fail now. With `--strict` a missing `herb-lint` binary fails the run when there are templates to lint: install it, or leave the tool out with `--except herb-lint`. [Configuration](docs/configuration.md#herb) has the details.
- In a project with a `package-lock.json`, umarell runs `npm audit --omit=dev` when `npm` is installed, on a whole project or when the lockfile is among the selected files. An advisory in a production dependency fails the run, so a run that passed can fail now. `audit-level` and `include` in the project's `.npmrc` set what fails and what is audited. It needs the network. The tool is named `npm-audit`, and `--except npm-audit` leaves it out.
- `npm-lockfile` fails the run when `package-lock.json` holds a package from a host that is neither `registry.npmjs.org` nor a registry the project's `.npmrc` sets (`registry=`, `@scope:registry=`), a package over plain HTTP, or one without an integrity hash, so a run that passed can fail now. It leaves git packages over a secure connection, local packages and the ones bundled inside another package alone, and needs nothing installed. A lockfile of version 1 fails too. `--except npm-lockfile` leaves it out. [Umarell's own checks](docs/checks.md#npm-lockfile) has the rules.
- When `jscpd` 5.5.0 or newer is installed, in the project's `node_modules` or on the `PATH`, umarell lists the duplicated ERB, HTML, CSS and SCSS blocks that the files selected with `-m`, `--changed` or targets have now and the base lacks. It is advisory, so a block it lists does not fail the run. With `--strict` a missing `jscpd` binary, or one older than 5.5.0, fails the run when a selected file is a template or a stylesheet, so a run that passed can fail now: install it, or leave the tool out with `--except jscpd`. A project's `.jscpd.json` sets the formats, the size of a block and the files left out. [Configuration](docs/configuration.md#jscpd) has the details.

### Added

- `require 'umarell/minitest'` in a test helper records which tests ran which lines, as `umarell/rspec` does for specs.
- `cassettes.advisory: false` in `.umarell.yml` makes a `cassettes` finding fail the run, in every format and for every selection of files. Without it `cassettes` is advisory, as before.
- `escapes.advisory: false` in `.umarell.yml` makes an `escapes` finding fail the run, in every format. Without it `escapes` is advisory, as before.
- With `-m`, `--changed`, a file or several targets, `specs` lists the selected Ruby files under `app/` and `lib/` that have no spec or test file where the project's layout puts one. It is advisory.
- When nothing changed since the ref given to `--base`, umarell says so on standard error: `umarell: nothing changed since REF: is it the branch this one started from?`. The run goes on and its exit status stays the same.
- `erb_lint.cache: true` in `.umarell.yml` has erb_lint cache its results on a whole-project run without `-a`, in `umarell/erb_lint` under `$XDG_CACHE_HOME` or `~/.cache`. A second run lints only the templates that changed. [Configuration](docs/configuration.md#erb_lint) says when a cached result can be wrong.
- `coverage.report` in `.umarell.yml` names the SimpleCov report `umarell coverage` reads, for a project that changed `SimpleCov.coverage_dir`. Default: `coverage/coverage.json`.

### Changed

- On a Rails application with no `.reek.yml`, reek and `smells` use umarell's own configuration. It turns off IrresponsibleModule, DuplicateMethodCall, UtilityFunction, NilCheck and MissingSafeMethod, turns off InstanceVariableAssumption in controllers, and leaves out `db` and `config`. A project with a `.reek.yml` is not affected. [Configuration](docs/configuration.md#reek) has the details.
- bundler-audit reads `config/bundler-audit.yml`, the file Rails generates, when the project has no `.bundler-audit.yml`. It ignored that file, so an advisory listed there failed the run.
- `escapes` reports lines added to `config/bundler-audit.yml`.
- `escapes` reports `biome-ignore` comments.
- `escapes` reports `herb:disable` and `herb:linter ignore` comments.
- `escapes` reports `jscpd:ignore-start`, wherever a line has it.
- Umarell runs the `biome` in the project's `node_modules/.bin` when there is one, and the one on the `PATH` otherwise. A project that has both gets the version its `package.json` pins.
- Umarell's RuboCop configuration for a Rails application turns `Style/Documentation` off. A project with its own `.rubocop.yml` is not affected.
- `smells` runs its Qlty and reek commands on the working tree and on the base at the same time, so it takes less time.
- `smells` checks out only the files it compares from the base, so it takes less time on a large repository. It still checks out the whole base when the selected files repeat code, because Qlty looks for the other copies in every file, and when one of them is a symbolic link at the base.
- `umarell mutations` runs half as many workers as the machine has cores, up to 8, in a project without an `app` folder. It ran one. A project whose specs share a database or a port needs `mutations.workers: 1` in `.umarell.yml`. A project with an `app` folder still gets one worker.
- Umarell keeps brakeman's scan of the base in `umarell/brakeman` under `$XDG_CACHE_HOME` or `~/.cache`, so a later run on the same day does not scan an unchanged base again. [Configuration](docs/configuration.md#brakeman) says when it scans again.
- For a controller such as `app/controllers/posts_controller.rb`, `umarell mutations` also runs `spec/requests/posts_spec.rb`, the name rspec-rails generates. It looked only for `posts_controller_spec.rb`.
- With `-m`, `--changed`, a file or several targets, actionlint and zizmor leave out a file in a subfolder of `.github/workflows`, as a whole-project run does. GitHub does not run those.

## [4.0.0] - 2026-12-28

### Breaking

- A tool that passed prints nothing. Its line in the summary is all a run shows of it. `--verbose` prints every tool's output, as 3.0.0 did. This applies to `umarell coverage` and `umarell mutations` too, and to `-a`: add `--verbose` to see what rubocop corrected.
- Umarell's own lines start with `==> ` where they started with `~~~~~~~ [Umarell] `: the opening line, the line above a tool's output and the totals.
- The summary is a table with one row per tool: name, state, then the seconds it took or the reason it was skipped. A script that matched `rubocop: failed` in the summary matches `^rubocop +failed` now, or reads `--format json`.
- `umarell mutations` is skipped when the change leaves nothing to undo, as when it only deletes lines, and the summary says why. It passed, with `Mutants: 0`. In the JSON document its status is `skipped`.
- `umarell coverage` fails when a changed Ruby file is newer than `coverage/coverage.json`, and names the file. It passed on a stale report. Run the specs and the check in the same CI job.
- With `-m`, `--changed`, a file or several targets, `qlty` checks the whole project against its limits, and brakeman scans the whole application, and bundler-audit runs when `Gemfile.lock` is among the selected files. Brakeman lists the warnings located in the selected files or in a view it reports they render, one per line as `file:line: (check) message`. A warning a selected file causes elsewhere may show only in a whole-project run, and a file brakeman cannot parse fails the run, selected or not. The three were skipped, so a run that passed can fail now. Without the lockfile bundler-audit is still skipped, and the summary says `Gemfile.lock is not among the selected files`.

### Added

- On a terminal the last line of a text run names the tools umarell is still waiting for, such as `waiting for brakeman, smells`. It is redrawn as tools end and is gone when the run is done. A pipe, a file and a dumb terminal do not get it.
- On a terminal, `umarell mutations` counts the changes it has tried on its waiting line, as in `waiting for mutations, 12 of 40 changes tried`.
- An unknown tool name or option names the closest one: `unknown tool: rubocp (did you mean rubocop?)`.
- The summary shows the seconds each tool took, as in `rubocop  failed  1.5s`, and the totals end with the seconds of the whole run.
- In the JSON document each tool that ran has `seconds`, the time it took, as in `{"name":"rubocop","status":"failed","seconds":1.5}`. A skipped tool has none.
- `--verbose` prints the output of passing tools.
- `--format github` prints one GitHub Actions annotation per finding, so the findings show on the pull request's diff. [GitHub annotations](docs/github-annotations.md) describes it.
- `--format compact` prints each finding as `file:line: (rule) message` under its tool, in place of the tool's own report.
- An unknown `--format` names the valid ones: `invalid argument: --format xml (use text, json, github or compact)`.
- `FORCE_COLOR=1` colours umarell's lines when the output is not a terminal, as in a GitHub Actions log. `NO_COLOR` still wins.
- `cassettes` checks the VCR cassettes of the project: the YAML files git does not ignore that have an `http_interactions` key. It lists a credential header or request URI parameter recorded without a `<PLACEHOLDER>`, a recorded `Set-Cookie`, a response with status 0 and a cassette with no interactions. It is advisory.
- `escapes` lists the suppressions the selected files add since the base: a `rubocop:disable`, `rubocop:todo`, `:reek:`, `:nocov:`, `simplecov:disable`, `shellcheck disable=`, `hadolint ignore=`, `zizmor: ignore`, `erblint:disable` or `trufflehog:ignore` comment, lines added to `.rubocop_todo.yml`, `config/brakeman.ignore` or `.bundler-audit.yml`, and a Qlty limit raised or removed in `.umarell.yml`. It is advisory, and runs with `-m`, `--changed` or targets. With `--strict` it fails when git finds no base, as `smells` does.

### Changed

- Umarell reads brakeman's report when `config/brakeman.yml` sets `:output_files:`. A run with warnings failed there with `exited with status 3 and printed nothing`. Brakeman does not write the files named there when umarell runs it.
- A text run of every tool starts with `Running 14 tools`, and the JSON document lists two more tools.
- An offense without a line prints as `file: (rule) message`. It printed `file:: (rule) message`.
- `umarell mutations` undoes each edit on its own when git's `diff.interHunkContext` is set. It undid edits close to each other as one. It also undoes the edits in a file that `.gitattributes` marks `-diff`, where it found none.
- shellcheck finds the project's shell scripts when git's `grep.fullName`, `submodule.recurse` or `color.ui=always` is set. With the first it was skipped for a project in a subfolder of its repository, with the second it checked the scripts of submodules, and with the third it was always skipped.
- ctrl-c stops a run with `umarell: interrupted` and exit status 130. It printed a Ruby backtrace.
- A mistyped option is reported on one line. The suggestion was on a second line, before the pointer to the help.

## [3.0.0] - 2026-12-27

### Breaking

- Seven new tools run by default: trufflehog, shellcheck, hadolint, actionlint, zizmor, smells and qlty. A project that passed may see new failures from them. `--except <tool>` leaves one out.
- Several targets are all analyzed. Version 2.0.0 analyzed the last one and ignored the rest.
- A target that does not exist stops the run with exit status 1. Version 2.0.0 handed it to the tools, and with `-m` it printed `no modified files`.
- The tools run at the same time and print when they finish, so their output is no longer coloured or streamed. With `-a` they run one after another, and print when they finish too.
- A tool's output comes under a line with its state, such as `rubocop: failed`. The `Running rubocop` and `rubocop run complete` lines are gone. A tool that printed nothing, or was skipped, appears only in the summary.
- `coverage` and `mutations` as a first argument are subcommands. Write `umarell ./coverage` to analyze a folder with that name.
- Requires undercover 0.10.0 and prism 1.5 or newer.

### Added

- `--changed` analyzes the files changed since the base, committed or not. `--base <ref>` names another base.
- `--only` and `--except` choose the tools to run.
- `--strict` fails the run when an external tool cannot run. Without it the tool is skipped, and umarell prints the link to its install page.
- trufflehog looks for secrets in the changed files, and umarell prints where each one is, never the secret. shellcheck checks shell scripts, hadolint checks Dockerfiles, and actionlint and zizmor check GitHub workflows.
- `smells` lists the code smells the selected files have now and lacked at the base. It is advisory: it prints them and does not fail the run.
- `qlty` fails when the project's smells, debt or complexity pass the limits it committed.
- The `advisory` status, in the summary and in the JSON document.
- A text run starts with a line such as `Running 12 tools`, printed before any tool is done. A run of several tools ends with the totals, such as `2 failed, 1 passed, 9 skipped`.
- On a terminal umarell colours its lines by state: red for failed, yellow for advisory, green for passed, dim for skipped. `TERM=dumb` turns the colours off, as `NO_COLOR` does.
- A tool that fails without printing anything says its exit status.
- `umarell --help` lists the tools and the subcommands, and the help of a subcommand says what it does.
- `.umarell.yml` holds the qlty limits and the settings of `umarell mutations`.
- `umarell coverage` fails when no spec ran a changed line.
- `umarell mutations` undoes each change that adds or edits code, in a copy of the project, and lists the ones no spec notices. It leaves out a change that only deletes lines, and prints how many it left out.
- `require 'umarell/rspec'` in a spec helper records which specs ran which lines, so that `umarell mutations` runs only the specs that reach each change.

## [2.0.0] - 2026-12-24

### Breaking

- Requires Ruby 3.3 or newer.
- `umarell` no longer rewrites files unless `-a` is given. Earlier versions passed `-a` to rubocop and erb_lint on every run.
- Exits with status 1 when a tool reports offenses, fails, or is not installed. Earlier versions always exited 0.
- fasterer is no longer run and is no longer a dependency.
- Brakeman runs only on projects with an `app` folder. Elsewhere umarell prints that it was skipped.
- With `-m` or a file target, bundler-audit and brakeman are skipped, because they analyze whole projects, and the other tools receive only the files they support.
- A project without a RuboCop configuration is analyzed with umarell's: rubocop-performance, rubocop-rake, rubocop-rspec, rubocop-factory_bot and rubocop-capybara, plus rubocop-rails and rubocop-rspec_rails when the project has an `app` folder, with new cops enabled and `error` as the name of a rescued exception. A project with its own configuration is analyzed as before.
- Requires rubocop 1.72.1, rubocop-performance 1.24, rubocop-rails 2.30, rubocop-rake 0.7 and rubocop-rspec 3.5 or newer, the first releases that load as RuboCop plugins.
- rubocop and reek run with `--force-exclusion`: a file their configuration excludes is skipped even when it is passed explicitly.
- Runs `erb_lint` instead of the deprecated `erblint` executable; erb_lint 0.7.0 or newer is required.
- Umarell's own lines are no longer coloured when the output is not a terminal or when `NO_COLOR` is set.

### Added

- `--format json` prints one JSON document with the offenses of every tool (`tool`, `file`, `line`, `rule`, `message`) and each tool's status.
- `--quiet` prints only the output of failing tools.
- A summary line per tool at the end of every run.
- Gems installed under `vendor/bundle`, where `ruby/setup-ruby` puts them with `bundler-cache: true`, are left out of what rubocop, reek and erb_lint analyze.

### Changed

- The gem no longer ships the README image.
- Umarell's own errors, such as an invalid option, go to standard error.

### Fixed

- Targets with spaces or shell metacharacters are passed to the tools as they are; commands no longer go through a shell. A file whose name starts with `-` is not read as an option.
- `-m` with nothing modified prints `no modified files` instead of analyzing the whole project, and deleted files are no longer passed to the tools.
- `-m` also picks files whose changes are staged.
- `-m` outside a git repository exits with an error.
- `--autofix=yes` prints an option error instead of a backtrace.
- A project with no ERB templates no longer makes erb_lint report an error.

[5.0.0]: https://github.com/filippoliverani/umarell/compare/v4.0.0...v5.0.0
[4.0.0]: https://github.com/filippoliverani/umarell/compare/v3.0.0...v4.0.0
[3.0.0]: https://github.com/filippoliverani/umarell/compare/v2.0.0...v3.0.0
[2.0.0]: https://github.com/filippoliverani/umarell/compare/v1.5.0...v2.0.0
