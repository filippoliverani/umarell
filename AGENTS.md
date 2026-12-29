# Umarell

## Gate

- `bundle exec rake` (specs and RuboCop): `0 failures` and `no offenses detected`.
- `bundle exec reek .`: read the printed line, `0 total warnings`. Give reek the path: without one it reads standard input in a non-interactive shell and reports nothing.
- `bundle exec exe/umarell` and `bundle exec exe/umarell --format github` exit 0. CI runs the second.
- The site: `node --test site/*.test.mjs`, then `cd site && npm ci && npm run build`. Both exit 0.

Reek runs on its defaults, with no `.reek.yml` and no `:reek:` comments. When it warns, change the shape of the code.

## Code

- Everything umarell knows about a bundled tool is one `Umarell::Tool` row in `lib/umarell/cli.rb`. A tool's JSON is parsed by one function in `lib/umarell/parsers.rb`, tested against a recorded fixture in `spec/fixtures/`.
- A row holds the tool's flags, or names the `analysis` that runs it. An external tool's row names its binary and the URL of its install page in `binary`, with `folder: Binary::NODE_MODULES` when npm installs it.
- A row's `options` are what umarell needs to run the tool and read its output. A default the project's own configuration can express goes in `config_options`, a function that returns nothing when the project sets it.
- A file pattern the tool's own configuration can set is read from that configuration in the row's function in `lib/umarell/targets.rb`, as `Targets.templates` does for erb_lint's `glob`.
- A default no tool file can express is a key in `.umarell.yml`, with its default in `Config`.
- What a row is pointed at is one function in `lib/umarell/targets.rb`.
- Never call `Dir.chdir` in `lib/`: the tools run in threads and share the current directory. Pass `chdir:` to the command.
- Record the trufflehog fixture from a freshly generated RSA key, with `--no-verification --results=verified,unknown,unverified --json`. Then scan the fixture with the row's own flags: it must exit 0, or umarell's own run fails on it.
- Commands run without a shell: pass `Process.spawn` and `Open3` an argument list, never a command string, so a target with spaces or metacharacters stays literal.
- `spec/umarell/cli_spec.rb` runs the real `TOOLS` table with `Umarell::Command.new` stubbed and a real `Umarell::Request`. Add cases there instead of specs for `Tool` or `Request`.
- Run `git add -N` on a new file before `gem build`: the gemspec packages `git ls-files`.
- An install line, option, requirement, sample or tool link the site shows lives in `site/facts.mjs`, worded as README.md words it. Change both files together: the site build fails when they differ.
- A new gem dependency needs the maintainer's approval.
- Pin GitHub Actions by commit SHA, with the version in a comment.

## Release

- A change users can observe gets a line in `CHANGELOG.md` under a `## [x.y.z] - date` heading.
- The maintainer releases by hand. Do not tag, push or publish.
