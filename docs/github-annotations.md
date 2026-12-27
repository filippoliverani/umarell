# GitHub annotations

`--format github` prints each finding as a GitHub Actions [workflow command](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-commands), which GitHub shows as an annotation on the pull request's diff. For the run in [Sample output](../README.md#sample-output) it prints this:

```
~~~~~~~ [Umarell] Running 14 tools

~~~~~~~ [Umarell] rubocop: failed in 1.5s
::error file=app/models/post.rb,line=11,title=Style/Sample::Use `sample` instead of `shuffle.first`.

~~~~~~~ [Umarell] reek: failed in 1.0s
::error file=app/models/post.rb,line=11,title=NilCheck::Post#byline performs a nil-check

~~~~~~~ [Umarell] bundler-audit: skipped (runs only on the whole project)
~~~~~~~ [Umarell] brakeman: skipped (runs only on the whole project)
~~~~~~~ [Umarell] rubocop: failed in 1.5s
~~~~~~~ [Umarell] erb_lint: skipped (no supported files)
~~~~~~~ [Umarell] reek: failed in 1.0s
~~~~~~~ [Umarell] trufflehog: passed in 0.9s
~~~~~~~ [Umarell] shellcheck: skipped (no supported files)
~~~~~~~ [Umarell] hadolint: skipped (no supported files)
~~~~~~~ [Umarell] actionlint: skipped (no supported files)
~~~~~~~ [Umarell] zizmor: skipped (no supported files)
~~~~~~~ [Umarell] smells: skipped (no .qlty/qlty.toml)
~~~~~~~ [Umarell] qlty: skipped (runs only on the whole project)
~~~~~~~ [Umarell] cassettes: skipped (no cassettes)
~~~~~~~ [Umarell] escapes: passed in 0.1s
~~~~~~~ [Umarell] 2 failed, 2 passed, 10 skipped in 1.6s
```

* The findings of a failed tool are errors, and those of an advisory tool are warnings. The exit status is the one of a text run.
* A failed tool with no finding to list prints what it printed, as in a text run.
* `-q` and `--verbose` change nothing in this format.
* Run umarell from the repository's root directory, so that the paths match the files of the pull request.
* GitHub shows at most 10 errors and 10 warnings per step. The log holds every line.
