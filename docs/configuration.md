# Configuration

Each tool umarell runs reads its own configuration file, named in the [tables of the README](../README.md#tools-included). This page covers `.umarell.yml`, which is umarell's own file, and what umarell changes for RuboCop, erb_lint and Brakeman.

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
* `mutations.command`: the command that runs the specs in each sandbox. Default: `bundle exec rspec`, or in a project with a `test` folder and no `spec` folder `bin/rails test` when it has an `app` folder and `bundle exec minitest` when it has none. Umarell adds the spec files to it, and before them `--fail-fast --order defined` in an RSpec project and `--fail-fast` in a Rails application with a `test` folder.
* `mutations.workers`: how many sandboxes run at the same time. Default: 1.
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

## RuboCop

When RuboCop finds no configuration in the project or in your home folder, umarell gives it [its own](../config/ruby/rubocop/config.yml). It loads rubocop-performance, rubocop-rake, rubocop-rspec, rubocop-minitest, rubocop-factory_bot and rubocop-capybara, plus rubocop-rails and rubocop-rspec_rails when the project has an `app` folder. It enables new cops and wants a rescued exception to be named `error`.

The cops of rubocop-minitest look at the files in a `test` folder and at files named `*_test.rb`. To leave them out, give the project a `.rubocop.yml`: umarell's configuration then steps aside.

A `.rubocop.yml` in a subfolder still applies to that subfolder, and a `--config` in a `.rubocop` options file still wins.

When the project has its own configuration, name the plugins you want under `plugins:`. Umarell installs all eight.

## erb_lint

With `-m`, `--changed`, a file or several targets, umarell picks the files with erb_lint's default glob and ignores a `glob` set in `.erb_lint.yml`.

## Brakeman

Umarell passes `-w2` unless `config/brakeman.yml` sets `:min_confidence:`, so by default Brakeman reports the warnings it has high or medium confidence in. In the file 0 keeps high only, 1 is the default umarell brings and 2 adds the weak ones. Umarell also passes `-o /dev/stdout`, so it can read the report. Brakeman then does not write the files that `:output_files:` names in `config/brakeman.yml`.

Brakeman reads `config/brakeman.yml` by itself. Put what narrows the scan there, such as `:only_files:` and `:skip_files:`. With no warning left outside the selected files, a run under `-m`, `--changed` or targets scans once and does not scan the base.

When git ignores `Gemfile.lock`, the base has none, and umarell scans the base with the lockfile the project has now. A gem whose version changed there does not add a warning under a selection. `umarell --only brakeman` lists every warning on the lockfile.
