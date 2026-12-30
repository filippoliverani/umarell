# JSON output

`--format json` prints one JSON document on one line. For the run in [Sample output](../README.md#sample-output) it holds this, wrapped here for reading:

```json
{
  "version": "5.0.0",
  "tools": [
    { "name": "bundler-audit", "status": "skipped" },
    { "name": "brakeman", "status": "passed", "seconds": 0.4 },
    { "name": "rubocop", "status": "failed", "seconds": 1.5 },
    { "name": "erb_lint", "status": "skipped" },
    { "name": "reek", "status": "failed", "seconds": 1.0 },
    { "name": "trufflehog", "status": "passed", "seconds": 0.9 },
    { "name": "shellcheck", "status": "skipped" },
    { "name": "hadolint", "status": "skipped" },
    { "name": "actionlint", "status": "skipped" },
    { "name": "zizmor", "status": "skipped" },
    { "name": "biome", "status": "skipped" },
    { "name": "herb-lint", "status": "skipped" },
    { "name": "npm-audit", "status": "skipped" },
    { "name": "smells", "status": "skipped" },
    { "name": "qlty", "status": "skipped" },
    { "name": "jscpd", "status": "skipped" },
    { "name": "cassettes", "status": "skipped" },
    { "name": "escapes", "status": "passed", "seconds": 0.1 },
    { "name": "npm-lockfile", "status": "skipped" },
    { "name": "specs", "status": "passed", "seconds": 0.0 }
  ],
  "offenses": [
    { "tool": "rubocop", "file": "app/models/post.rb", "line": 11, "rule": "Style/Sample", "message": "Use `sample` instead of `shuffle.first`." },
    { "tool": "reek", "file": "app/models/post.rb", "line": 11, "rule": "ControlParameter", "message": "Post#byline is controlled by argument 'anonymous'" }
  ]
}
```

## Tools

* `status` is `passed`, `failed`, `skipped` or `advisory`. An advisory tool has offenses to look at and does not fail the run.
* `seconds` is the time the tool took, rounded to one decimal. A skipped tool has none, and the document does not say why it was skipped: a text run does.
* `output` is what a failed tool printed, and is there only when the tool has no offense to list. When the project has no `Gemfile.lock`, bundler-audit prints nothing in this format, so its `output` is `exited with status 1 and printed nothing`. `bundler-audit check` shows the reason.

When `-m` or `--changed` finds no files and no deleted ones, umarell exits 0 and both lists are empty: `{"version":"5.0.0","tools":[],"offenses":[]}`. When the change only deletes files the tools run, and `tools` lists each of them: `skipped` when the tool had nothing to check.

When umarell stops before any tool starts, for example on an invalid option or a target that does not exist, it prints its message to standard error and no document.

## Offenses

Every offense has `tool`, `file`, `line`, `rule` and `message`. These tools fill them in their own way:

| Tool | `file` and `line` | `rule` |
| --- | --- | --- |
| bundler-audit | `Gemfile.lock` and `null` | the advisory's id, or `insecure_source` |
| trufflehog | where the secret is | the detector; the secret is never in the document |
| herb-lint | where the offense is | Herb's rule, such as `parser-no-errors` |
| npm-audit | `package-lock.json` and `null` | the advisory's id, such as `GHSA-xvch-5gv4-984h`. A failed run also lists the advisories below the project's `audit-level`, a passed one lists none |
| jscpd | where the block starts in the selected file | jscpd's kind of clone, such as `exact` |
| `qlty` | `null` and `null` | the limit's key, such as `smells` |
| `cassettes` | the cassette and `null` | one of [its rules](checks.md#cassettes) |
| `escapes` | the added line; `.umarell.yml` and `null` for a Qlty limit | the tool it silences, such as `rubocop` |
| `npm-lockfile` | `package-lock.json` and the line where the package starts, or `null` when umarell finds none | one of [its rules](checks.md#npm-lockfile) |
| `specs` | the source file and `null` | `no-spec` |
| `coverage` | the uncovered line | `uncovered` |
| `mutations` | where the change starts | `survived`, `survived-uncovered` when no spec process ran the lines, or `unproven` when the specs fail in the copy without the mutation too |

SimpleCov counts no lines in a changed file no spec loaded, so there the `line` of a `coverage` offense is where each class or method starts.

The [subcommands](specs.md) print the same document with one entry in `tools`.

### Paths

Run umarell from the project's root directory and every `file` is relative to it. In a project with a `vendor/bundle` or a `tmp/mutants` folder, reek's paths start with `./` when it analyzes the whole project. With a folder as the target, as in `umarell some/app --format json`, the paths have two bases:

* rubocop, erb_lint and reek: the current directory, as in `some/app/lib/a.rb`.
* brakeman, trufflehog, shellcheck, hadolint, actionlint, zizmor, biome, herb-lint, npm-audit, `cassettes` and `npm-lockfile`: the target, as in `lib/a.rb`.

## Claude Code hook

To run umarell after every edit, add this hook to `.claude/settings.json`:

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
