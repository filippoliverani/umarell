# Checking the specs

`umarell coverage` and `umarell mutations` check the change since the base, committed or not. The base is the one [`--changed` uses](../README.md#which-files-each-run-checks), and `--base` names another.

Both work with RSpec and with minitest. Umarell reads the folders of the project: with a `spec` folder it is an RSpec project, and without one a `test` folder makes it a minitest project. On this page a spec is a test file of either.

```
Usage: umarell coverage [options] [path ...]
Usage: umarell mutations [options] [path ...]
```

They take `--base`, `-q`, `--verbose`, `-f` and `-h`, which work as in [Options](../README.md#options).

They need a git repository and a base to compare with, and stop with exit status 1 without them.

When nothing is found, the run prints only its opening line and its summary line; `--verbose` prints the tool's report too.

## umarell coverage

Runs [undercover](https://github.com/grodowski/undercover) on the project's SimpleCov report and fails when a changed line or branch was not run by any spec. With paths, it checks only the changes in those files.

SimpleCov and undercover come with umarell. Make SimpleCov write the report, at the top of `spec/spec_helper.rb`:

```ruby
require 'simplecov'
require 'undercover/simplecov_formatter'

SimpleCov.formatter = SimpleCov::Formatter::Undercover
SimpleCov.start do
  add_filter(%r{^/spec/})
  enable_coverage(:branch)
end
```

Then run the specs before each check:

```sh
bundle exec rspec
bundle exec umarell coverage
```

With minitest, put the same lines at the top of `test/test_helper.rb`, before `require 'minitest/autorun'` or `rails/test_help`, with `add_filter(%r{^/test/})`, and run the tests with `bin/rails test` or `bundle exec minitest` before the check.

Here the change added an early return for `nil`, and no spec takes it:

```
$ umarell coverage
==> Running coverage

==> coverage: failed in 0.8s
undercover: 👮‍♂️ some methods have no test coverage! Please add specs for methods listed below
🚨 1) node `add` type: instance method,
      loc: lib/tally.rb:4:8, coverage: 50.0%
4:   def add(number) hits: n/a
5:     return @total if number.nil? hits: 1 branches: 1/2
6: 
7:     @total += number hits: 1
8:   end hits: n/a
Undercover finished in 0.0168s

coverage  failed  0.8s
```

* `0`: every changed line that can run was run, or nothing changed.
* `1`: a changed line was not run, the report is missing, or the report is older than a changed Ruby file.

By default undercover leaves out the files under `test`, `spec`, `db`, `config` and `vendor`, and those named `*_test.rb` or `*_spec.rb`.

The report is `coverage/coverage.json`, or the file [`coverage.report`](configuration.md#umarellyml) names in `.umarell.yml`.

A report older than the sources proves nothing. When a changed `*.rb`, `*.rake` or `*.ru` file, or a `Rakefile`, was modified after the report was written, umarell fails before undercover runs and names the file: `umarell: coverage/coverage.json is older than lib/tally.rb: run the specs again`. With paths it looks only at those files. It compares modification times, so in CI run the specs and the check in the same job: a checkout writes every file anew, and a report restored from another job is older than all of them.

While undercover runs, umarell stages new files, because undercover reads only what git tracks, and it puts the index back afterwards. If the process is killed before that, `git reset` unstages them.

## umarell mutations

Undoes one change at a time in a copy of the project and runs the specs of the changed files against each copy. When the specs still pass, no spec notices that change: the mutant survived.

It takes the changed files under `lib`, and under `app` when the project has one. For the change above, in a project that [records its spec runs](#which-specs-it-runs), it prints:

```
$ umarell mutations
==> Running mutations

==> mutations: advisory in 41.2s
Specs: spec/tally_spec.rb
Spec selection: per mutant, from the recorded coverage run
lib/tally.rb:5 revert 2-line hunk: SURVIVED
Mutants: 1, survived: 1, unproven: 0, advisory

mutations  advisory  41.2s
```

Each mutant gets one of these verdicts:

| Verdict | Meaning |
| --- | --- |
| `killed` | a spec failed, so the specs notice the change |
| `SURVIVED` | the specs pass without the change |
| `SURVIVED, uncovered` | in the recorded run no spec process ran these lines, so umarell runs no spec for this mutant |
| `UNPROVEN` | the specs fail in the copy without the mutation too, so they say nothing about the change |

The check can take minutes. On a terminal the last line counts the changes it has tried, as in `waiting for mutations, 12 of 40 changes tried`. In a pipe or a file umarell prints nothing between `Running mutations` and the end.

* `0`: the check ran, survivors or not, because they are advisory. A check that umarell skips, with no changed source file, no change to undo or no spec to run, exits 0 too.
* `1`: the specs fail before any mutation. A mistyped `mutations.command` ends the same way.

There is no time limit: when undoing a change makes the specs loop forever, the run does not end. Stop it with ctrl-c.

### Before the first run

* Ignore `tmp/mutants` in git. That is where the copies live.
* Without an `app` folder, umarell runs several copies at the same time. When the specs share a database or a port, set [`mutations.workers`](configuration.md#umarellyml) to 1.
* To use more than one worker with a database, create one test database per worker, as [parallel_tests](https://github.com/grosser/parallel_tests) does. Each copy runs with its own `TEST_ENV_NUMBER`: empty for the first, then `2`, `3` and so on.
* List under [`mutations.copy` and `mutations.link`](configuration.md#umarellyml) the ignored files the specs need. A link to a folder outside the project is left out of the copies too, unless `mutations.link` names it.

### Which changes it undoes

In a new file it empties one method at a time instead of undoing the change.

It leaves out a change that only deletes lines, or that adds only comments and blank lines. When it leaves out changes that only delete lines, a line below the totals counts them: `Changes that only delete lines, not checked: 2`. A run that finds nothing prints the totals and that line only with `--verbose`.

When no change is left to undo, umarell runs no spec and skips the check:

```
$ umarell mutations
==> Running mutations

mutations  skipped  no change to undo, changes that only delete lines: 2
```

### Which specs it runs

| Project | Source | Spec |
| --- | --- | --- |
| without an `app` folder | `lib/tally.rb` | `spec/tally_spec.rb` |
| with an `app` folder | `lib/tally.rb` | `spec/lib/tally_spec.rb` |
| | `app/models/post.rb` | `spec/models/post_spec.rb` |
| | `app/controllers/posts_controller.rb` | `spec/controllers/posts_controller_spec.rb`, `spec/requests/posts_controller_spec.rb` and `spec/requests/posts_spec.rb` |
| with a `test` folder | `lib/tally.rb` | `test/tally_test.rb` or `test/test_tally.rb` |
| with a `test` and an `app` folder | `lib/tally.rb` | `test/lib/tally_test.rb` |
| | `app/models/post.rb` | `test/models/post_test.rb` |

`test/test_helper.rb` is never taken for a test file.

To choose the files yourself, name the sources and the specs, as files or folders: `umarell mutations lib/tally.rb spec/tally_spec.rb`. Umarell does not look up the specs of the sources you name. Without any spec it checks nothing and exits 0:

```
$ umarell mutations lib/tally.rb
==> Running mutations

mutations  skipped  no specs to run the mutants against
```

[`mutations.command`](configuration.md#umarellyml) sets the command that runs the specs, and its description lists the default for each kind of project. The default for a minitest project without an `app` folder, `bundle exec minitest`, needs minitest 6. With minitest 5 set the command to `bundle exec ruby -Itest -e 'ARGV.each { |file| require "./#{file}" }'`.

To run only the specs that reach each mutant, add this line after `SimpleCov.start`, ignore `coverage` in git too, and run the specs before the check:

```ruby
require 'umarell/rspec'
```

With minitest the line is `require 'umarell/minitest'`, after `SimpleCov.start` and after `require 'minitest/autorun'` or `rails/test_help`. With Rails' `parallelize` the record is not used, and umarell runs every selected test for every mutant.

It records what each spec process ran, so it narrows the choice when the specs run in several processes. Umarell reads the record from the `coverage` folder, whatever `coverage.report` says, and uses it only when that run passed and no file has changed since. Otherwise it runs every selected spec for every mutant, and says so.
