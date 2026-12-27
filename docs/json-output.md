# JSON output

`--format json` prints one JSON document on one line. For the run in [Sample output](../README.md#sample-output) it holds this, wrapped here for reading:

```json
{
  "version": "3.0.0",
  "tools": [
    { "name": "bundler-audit", "status": "skipped" },
    { "name": "brakeman", "status": "skipped" },
    { "name": "rubocop", "status": "failed", "seconds": 1.5 },
    { "name": "erb_lint", "status": "skipped" },
    { "name": "reek", "status": "failed", "seconds": 1.0 },
    { "name": "trufflehog", "status": "passed", "seconds": 0.9 },
    { "name": "shellcheck", "status": "skipped" },
    { "name": "hadolint", "status": "skipped" },
    { "name": "actionlint", "status": "skipped" },
    { "name": "zizmor", "status": "skipped" },
    { "name": "smells", "status": "skipped" },
    { "name": "qlty", "status": "skipped" },
    { "name": "cassettes", "status": "skipped" },
    { "name": "escapes", "status": "passed", "seconds": 0.1 }
  ],
  "offenses": [
    { "tool": "rubocop", "file": "app/models/post.rb", "line": 11, "rule": "Style/Sample", "message": "Use `sample` instead of `shuffle.first`." },
    { "tool": "reek", "file": "app/models/post.rb", "line": 11, "rule": "NilCheck", "message": "Post#byline performs a nil-check" }
  ]
}
```

* `status` is `passed`, `failed`, `skipped` or `advisory`. An advisory tool has offenses to look at and does not fail the run.
* A tool that ran has `seconds`, the time it took, rounded to one decimal. A skipped tool has none.
* A failed tool with no offense to list has an `output` field with what it printed. When the project has no `Gemfile.lock`, bundler-audit prints nothing in this format, so its `output` is `exited with status 1 and printed nothing`. `bundler-audit check` shows the reason.
* When umarell stops before any tool starts, for example on an invalid option or a target that does not exist, it prints its message to standard error and no document.
* bundler-audit's offenses have `Gemfile.lock` as `file` and `null` as `line`. Those of `qlty` have `null` for both, and the limit's key as `rule`. Those of `cassettes` have `null` as `line`; their rule is `credential-header`, `set-cookie`, `status-0`, `no-interactions` or `unreadable`.
* The rule of an `escapes` offense is the tool it silences, such as `rubocop`. A raised Qlty limit has `.umarell.yml` as `file` and `null` as `line`.
* trufflehog's offenses name the detector and the line, never the secret.
* The subcommands print the same document with one entry in `tools`. The rule of a `coverage` offense is `uncovered`. The rule of a `mutations` offense is `survived`, `survived-uncovered` when no spec process ran the lines, or `unproven` when the specs fail in the copy without the mutation too.
* A `coverage` offense has the uncovered line as `line`. SimpleCov counts no lines in a changed file no spec loaded, so there `line` is where each class or method starts.
* With a directory target (`umarell some/app --format json`), brakeman's `file` is relative to that directory and the paths from rubocop, erb_lint and reek are relative to the current directory. The paths from trufflehog, shellcheck, hadolint, actionlint and zizmor are relative to the target.
* When `-m` or `--changed` finds no files, umarell exits 0 and the document has empty lists: `{"version":"3.0.0","tools":[],"offenses":[]}`.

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
