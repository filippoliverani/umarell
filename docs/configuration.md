# Configuration

Each tool umarell runs reads its own configuration file, named in the [tables of the README](../README.md#tools-included). This page covers `.umarell.yml`, which is umarell's own file, and what umarell changes or relies on in the configuration of the tools.

## .umarell.yml

Umarell's own settings live in `.umarell.yml`, in the project's root directory. The file is optional, and so is every key:

```yaml
qlty:
  limits:
    smells: 197
    debt_minutes: 18150
    complexity_per_1000_lines: 117.0
cassettes:
  advisory: false
escapes:
  advisory: false
erb_lint:
  cache: true
jscpd:
  optional: true
brakeman:
  arguments: ['--ensure-latest']
coverage:
  report: tmp/coverage/coverage.json
mutations:
  command: bin/rspec
  workers: 8
  copy: ['.env*', '.bundle/config', 'app/assets/builds/**/*']
  link: [node_modules, vendor/bundle]
  env:
    JS_RETRY_COUNT: '1'
```

* `qlty.limits`: the highest `smells`, `debt_minutes` and `complexity_per_1000_lines` the project accepts. A reading above its limit fails `qlty`. A limit you leave out is not checked, and without any the tool is skipped. When a reading is well below its limit, `--verbose` says how far the limit can come down.
* `cassettes.advisory`: `false` makes a `cassettes` finding fail the run. Default: `true`, which lists the findings and leaves the exit status alone.
* `escapes.advisory`: `false` makes a suppression the change adds fail the run. Default: `true`, which lists the suppressions and leaves the exit status alone.
* `erb_lint.cache`: `true` has erb_lint keep its results between whole-project runs. Default: `false`. [erb_lint](#erb_lint) says where the cache is and when a result in it can be wrong.
* `<tool>.optional`: `true` skips the tool when its binary is not installed, or is too old, even with `--strict`. Default: `false`. For trufflehog, shellcheck, hadolint, actionlint, zizmor, biome, herb-lint, npm-audit, `smells`, `qlty` and jscpd. Where the binary is installed the tool runs as usual, which `--except` does not do.
* `<tool>.arguments`: a list of flags umarell adds to the tool's command, for what the tool's own configuration file cannot set, such as Brakeman's `--ensure-latest`. Default: none. For bundler-audit, brakeman, rubocop, erb_lint, reek, trufflehog, shellcheck, hadolint, actionlint, zizmor, biome, herb-lint, npm-audit and jscpd. Umarell passes them as they are: a flag that changes what the tool prints can leave umarell unable to read it. `smells` does not pass reek's.
* `coverage.report`: the file `umarell coverage` reads, the one undercover's SimpleCov formatter writes. Default: `coverage/coverage.json`. Set it when the project changes `SimpleCov.coverage_dir`. A relative path starts at the project's root directory. A `--simplecov` in a `.undercover` file does not change it.
* `mutations.command`: the command that runs the specs in each sandbox. Default: `bundle exec rspec`, or in a project with a `test` folder and no `spec` folder `bin/rails test` when it has an `app` folder and `bundle exec minitest` when it has none. Umarell adds the spec files to it, and before them `--fail-fast --order defined` in an RSpec project and `--fail-fast` in a Rails application with a `test` folder.
* `mutations.workers`: how many sandboxes run at the same time. Default: half the machine's cores, at least 1 and at most 8, or 1 in a project with an `app` folder. Set it to 1 when the specs share a database or a port: specs that run at the same time can disturb each other and give wrong verdicts.
* `mutations.copy`: files git ignores that the specs need, copied into each sandbox. Default: none.
* `mutations.link`: folders git ignores that each sandbox links to instead of copying. Default: none. The specs run against the real folder, so list only folders they do not write to.
* `mutations.env`: environment variables for the specs. Default: none. Umarell unsets `COVERAGE` and `SPEC_OPTS` in the sandboxes unless you set them here.

To choose the first `qlty` limits, set each one high and run `umarell --only qlty --verbose`. It prints the number the limit can come down to:

```
Smells: 0, the limit is 197. It can come down to 10.
```

The paths in `copy` and `link` must be inside the project.

An unknown key or a value of the wrong kind stops the run with a message:

```
umarell: .umarell.yml: unknown key x
```

## bundler-audit

Bundler-audit looks for `.bundler-audit.yml` alone. Rails generates `config/bundler-audit.yml`, and its `bin/bundler-audit` names that file. When the project has it and no `.bundler-audit.yml`, umarell passes `--config config/bundler-audit.yml`.

## RuboCop

When RuboCop finds no configuration in the project or in your home folder, umarell gives it [its own](../config/ruby/rubocop/config.yml). It loads rubocop-performance, rubocop-rake, rubocop-rspec, rubocop-minitest, rubocop-factory_bot and rubocop-capybara, plus rubocop-rails and rubocop-rspec_rails when the project has an `app` folder. It enables new cops and wants a rescued exception to be named `error`. On a project with an `app` folder it also turns `Style/Documentation` off.

The cops of rubocop-minitest look at the files in a `test` folder and at files named `*_test.rb`. To leave them out, give the project a `.rubocop.yml`: umarell's configuration then steps aside.

A `.rubocop.yml` in a subfolder still applies to that subfolder, and a `--config` in a `.rubocop` options file still wins.

When the project has its own configuration, name the plugins you want under `plugins:`. Umarell installs all eight.

## reek

When reek finds no `.reek.yml` in the current directory, above it or in your home folder, umarell gives it its own: [one for a Rails application](../config/rails/reek.yml), a project with an `app` folder, and [one for any other project](../config/ruby/reek.yml). Both accept `e` as a variable name, because RuboCop's default wants a rescued exception named `e` and reek's default rejects every one-letter name.

The one for a Rails application also turns off the detectors that report how Rails code is usually written:

* `IrresponsibleModule`: controllers and models rarely carry a class comment.
* `DuplicateMethodCall`: `params[:id]` twice in an action is not a smell.
* `UtilityFunction`: helpers and jobs hold methods that use no instance state.
* `NilCheck`: a column can be null.
* `MissingSafeMethod`: a method such as `publish!` often has no `publish` beside it.
* `InstanceVariableAssumption`, in `app/controllers` only: a `before_action` sets the variable.

It also leaves out `db` and `config`, but only when you run umarell from the project's root directory. `smells` uses the same file as reek.

A project with its own `.reek.yml` keeps what the file says. To settle the two tools there, add `"/^e$/"` to `accept` under `UncommunicativeVariableName`, or set `PreferredName: error` under `Naming/RescuedExceptionsVariableName` in `.rubocop.yml`. An `accept` replaces reek's own list, so keep `"/^_$/"` in it.

When you adopt umarell on a project with many smells, `bundle exec reek --todo .` writes a `.reek.yml` that leaves today's smells out class by class, so reek fails only on new ones. That file replaces the configuration umarell brings. To keep what it sets, copy its settings from the file linked above into the new one: the `accept` list, and for a Rails application also the other `detectors`, `directories` and `exclude_paths`. When both files name a detector, put the settings of both under that one key. `--except reek` leaves the tool out. `smells` lists what a change adds either way.

## smells

`smells` compares the files you select with the same files at the base. To save time it reads only those files from the base, and reads the whole base when it finds repeated code or when a selected file is a symbolic link there. It uses your current `.qlty/qlty.toml` and `.reek.yml` on both sides.

Qlty reads code such as Ruby and JavaScript, for `smells` and for `qlty`, and does not read ERB, HTML, CSS or SCSS (Qlty 0.683.0): duplicated markup is what [jscpd](#jscpd) lists.

On a branch that changes a `.gitignore` or deletes `.reek.yml`, the base's copy of that file is not always read, so `smells` can list an old smell as new or miss a new one. It is advisory, so the exit status does not change.

## erb_lint

With `-m`, `--changed`, a file or several targets, umarell gives erb_lint the selected files that match the `glob` of `.erb_lint.yml`, and those that match erb_lint's default, `**/*.html{+*,}.erb`, when the file sets none. It reads the key from `.erb_lint.yml` itself: erb_lint does not take `glob` from a file named in `inherit_from`.

On the whole project erb_lint applies the `glob` itself. In a project with a `vendor/bundle` or a `tmp/mutants` folder umarell keeps the gems and the copies out. A `glob` that starts with `**/` is applied inside each top-level folder. For any other `glob`, such as `app/views/**/*.erb`, umarell names the files it matches outside those folders, and when it matches none, erb_lint is skipped. Start a `glob` that takes in most of the project with `**/`, so the files are not named one by one.

With `erb_lint.cache: true` in `.umarell.yml`, a whole-project run without `-a` has erb_lint cache its results, so the next run lints only the templates that changed. The cache is in `umarell/erb_lint` under `$XDG_CACHE_HOME`, or under `~/.cache`, never in the project. When umarell cannot create that folder, erb_lint runs without the cache. Runs on a selection of files do not use it, because erb_lint removes from a cache every result the run did not need.

The cache is off by default because erb_lint's key for a result leaves out the template's path. When a linter has an `exclude` or a setting that depends on the path, a template can get the result of an identical one elsewhere, or the one it had before it was moved, and pass with an offense. Turn the cache on only when no linter in `.erb_lint.yml` treats paths differently.

A new cache starts when one of these changes: the lockfile, the Ruby version, `erb_lint.arguments`, `.erb_lint.yml`, a file it reaches through `inherit_from`, `require`, `config_file_path` or `better_html_config`, or a custom linter in `.erb_linters`. Umarell does not see these changes, and a result from before them can be stale:

* a file that one of the required Ruby files requires in turn
* a file named in `inherit_from` by a glob or a URL
* gems that changed while the lockfile did not, as when erb_lint runs outside a bundle
* a RuboCop configuration in your home folder

After one of them, delete the `umarell/erb_lint` folder. Umarell never removes old caches, so delete it to free the space too. In CI, keep that folder between jobs to have the cache there.

## Brakeman

Umarell passes `-w2` unless `config/brakeman.yml` sets `:min_confidence:`, so by default Brakeman reports the warnings it has high or medium confidence in. In a project without that file, a `:min_confidence:` in `~/.brakeman/config.yml` counts too, or in `/etc/brakeman/config.yml` when your home folder has no such file. In the file 0 keeps high only, 1 is the default umarell brings and 2 adds the weak ones. Umarell also passes `-o /dev/stdout`, so it can read the report. Brakeman then does not write the files that `:output_files:` names in `config/brakeman.yml`.

Brakeman reads `config/brakeman.yml` by itself. Put what narrows the scan there, such as `:only_files:` and `:skip_files:`. `:ensure_latest:` has no effect there in Brakeman 8.1.1: pass `--ensure-latest` with `brakeman.arguments` in `.umarell.yml`. With no warning left outside the selected files, a run under `-m`, `--changed` or targets scans once and does not scan the base.

Umarell keeps Brakeman's report on the base in `umarell/brakeman` under `$XDG_CACHE_HOME`, or under `~/.cache`, never in the project. The report holds the warnings with their code, and only your user can read the file. The next run that needs the base takes the report from there. Umarell scans the base again when one of these changes:

* the files of the base
* the version of umarell, of Brakeman or of Ruby
* the options umarell passes to Brakeman
* `BUNDLE_GEMFILE`
* a `Gemfile.lock` git ignores
* `~/.brakeman/config.yml` or `/etc/brakeman/config.yml`
* the day, because Brakeman warns when a Rails or Ruby version nears its end of life

Umarell does not keep a report when Brakeman could not read a file of the base, or when the configuration sets `:ignore_file:`, which Brakeman looks for in the current folder and not in the base. When umarell cannot write the folder, it scans the base in every run that needs it. Each time it saves a report it deletes those older than a day. You can delete the folder at any time.

When git ignores `Gemfile.lock`, the base has none, and umarell scans the base with the lockfile the project has now. A gem whose version changed there does not add a warning under a selection. `umarell --only brakeman` lists every warning on the lockfile.

## actionlint and zizmor

zizmor asks for `uses: $/path` where a workflow names an action or a workflow of its own repository. That is GitHub's syntax since July 2026. actionlint 1.7.12 rejects it, so umarell has actionlint ignore that one error. Use `$/` and both pass. actionlint then does not check the inputs and secrets of a reusable workflow called that way.

## Biome

Umarell runs the `biome` in the project's `node_modules/.bin` when there is one, and the one on the `PATH` otherwise.

Umarell runs `biome lint` on the `.js`, `.mjs`, `.cjs`, `.jsx`, `.ts`, `.mts`, `.cts`, `.tsx`, `.css` and `.scss` files git tracks, or on those among the selected files. It lists errors only, and an error fails the run. To make a warning count, set its rule to `error` in `biome.json`. `-a` passes `--write`, which applies the fixes Biome considers safe.

Umarell needs Biome 2.3.0 or newer: an older one rejects `--css-parse-tailwind-directives` and the reporter umarell reads for `--format json`. Biome 2.3 skips `.scss` files without an error, so use 2.4.0 or newer to check them. Biome also skips a file larger than 1 MiB, and umarell does not show its warning. To check such a file, raise `files.maxSize` in `biome.json`.

When neither the project nor a folder above it has a `biome.json`, `biome.jsonc`, `.biome.json` or `.biome.jsonc`, umarell passes `--css-parse-tailwind-directives=true`, so Biome reads Tailwind 4 syntax, and leaves the project's `vendor/` folder out. It recognizes that folder only when you run umarell from the project's root directory: `umarell some/app -m` also lints a modified `some/app/vendor/x.js`.

When there is such a file, it decides both: umarell passes no Tailwind flag and hands over the files in `vendor/` too, and `files.includes` chooses among them.

A `biome.json` in a subfolder, such as `frontend/biome.json`, fails a run from the project's root directory on the files under it: `Found a nested root configuration`. Set `"root": false` in that file and keep a `biome.json` in the root directory too, even one that holds only `{}`. Without the second file, Biome ignores the first when you run it in the subfolder. Or leave the tool out with `--except biome`.

Biome runs whatever other linter the project has. A project that lints with ESLint or Stylelint is checked against Biome's recommended rules too. Turn off the rules you do not want in a `biome.json`, or leave the tool out with `--except biome`.

The directives of Tailwind 3, such as `@tailwind base;`, each fail `lint/suspicious/noUnknownAtRules`. Turn the rule off in `biome.json`. This one also keeps what umarell does by default:

```json
{
  "files": { "includes": ["**", "!vendor/**"] },
  "css": { "parser": { "tailwindDirectives": true } },
  "linter": { "rules": { "suspicious": { "noUnknownAtRules": "off" } } }
}
```

## Herb

Umarell runs the `herb-lint` in the project's `node_modules/.bin` when there is one, and the one on the `PATH` otherwise. `-a` passes `--fix`, which applies the fixes Herb considers safe.

`linter.failLevel` in `.herb.yml` sets the severity that fails the run, `error` when the file has none. Umarell passes the same level as `--log-level`, so herb-lint lists only what fails the run. When the file sets `linter.logLevel`, umarell passes nothing.

On a whole project herb-lint gets the project folder and applies its own patterns. Under `-m`, `--changed` or targets umarell chooses the templates, because herb-lint checks nothing and exits 0 when one of the files it is given is excluded. It hands over the selected files that match Herb's default patterns or an `include` of `.herb.yml`, and leaves out those that match a default exclude, such as `vendor/**/*`, or an `exclude` of the file. It reads both keys under `files` and `linter`.

herb-lint works from one root folder, and umarell finds it by the same rule: the nearest folder with a `.herb.yml`, going up from the template, or else the nearest one with a `.git`, `.herb`, `Gemfile`, `package.json`, `Rakefile`, `README.md`, `*.gemspec` or `config/application.rb`. That root can be a folder of the project, such as an engine with its own `README.md`, or a folder above it. The patterns and levels of `.herb.yml` apply from there. When the selected templates have more than one root, umarell runs herb-lint once for each. In a text run herb-lint names files from its root, and umarell prints a line such as `File names below start from engines/blog` above them. The other formats name files from the project.

A pattern that starts with `!`, or one such as `!(a|b)`, has no effect on that choice. When Herb excludes a selected file through one of them, herb-lint checks none of the selected files and passes, so write the pattern without it.

## jscpd

Umarell runs the `jscpd` in the project's `node_modules/.bin` when there is one, and the one on the `PATH` otherwise. It needs jscpd 5.5.0 or newer. An older one is skipped, or fails the run with `--strict` unless `jscpd.optional` is `true`.

jscpd runs when a selected file is a `.erb`, `.rhtml`, `.html`, `.htm`, `.xhtml`, `.css` or `.scss` file, or with any selected file when the project sets `format`.

Under `-m`, `--changed` or targets, jscpd scans the whole project and compares it with the base. Umarell lists the new duplicated blocks in the selected files, so a selected file that copies one you did not select is listed too. The comparison takes about a second more on a project with 900 templates and stylesheets.

Umarell brings three defaults. Each one gives way to the same key in the project's `.jscpd.json`, or under `jscpd` in its `package.json` when there is no `.jscpd.json`:

* `minTokens`: 100, the size of the smallest block jscpd lists. Write the key this way: jscpd also reads `min-tokens`, but umarell does not, and passes 100 over it.
* `format`: `erb`, `markup`, `css` and `scss`. A project that sets it gets the formats it names, scripts too, and `smells` can list the same block of a script.
* `ignore`: `**/*.svg` and `**/*.xml`, which jscpd counts as `markup`.

Umarell always passes `--exit-code=0 --threshold 100`, so `exitCode` and `threshold` in the project's file have no effect here. Neither do `absolute`, `baseline`, `deadCode`, `failOnEmpty`, `failOnNewClones` and `reportName`: when the project sets one of them, umarell gives jscpd a temporary copy of the configuration without them.

An edit inside a block that was already duplicated makes jscpd list what remains of the block as new. jscpd compares files of the same format only, so it does not find a `.scss` copy of a `.css` file.

jscpd skips a file from `jscpd:ignore-start` to `jscpd:ignore-end`, or to the end of the file when there is no end. [`escapes`](checks.md#escapes) lists a `jscpd:ignore-start` the change adds.

## npm-audit

Umarell runs `npm audit --omit=dev` in the project's folder. npm reads the project's `.npmrc`, and two of its keys change the result:

* `audit-level` sets the lowest severity that fails the run, such as `audit-level=high`. Without it, any vulnerability does.
* `include=dev` adds the development packages, which umarell leaves out otherwise.
