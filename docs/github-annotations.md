# GitHub annotations

`--format github` prints each finding as a GitHub Actions [workflow command](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-commands), which GitHub shows as an annotation on the pull request's diff. For the run in [Sample output](../README.md#sample-output) it prints this:

```
==> Running 14 tools

==> rubocop: failed in 1.5s
::error file=app/models/post.rb,line=11,title=Style/Sample::Use `sample` instead of `shuffle.first`.

==> reek: failed in 1.0s
::error file=app/models/post.rb,line=11,title=NilCheck::Post#byline performs a nil-check

bundler-audit  skipped  runs only on the whole project
brakeman       skipped  runs only on the whole project
rubocop        failed   1.5s
erb_lint       skipped  no supported files
reek           failed   1.0s
trufflehog     passed   0.9s
shellcheck     skipped  no supported files
hadolint       skipped  no supported files
actionlint     skipped  no supported files
zizmor         skipped  no supported files
smells         skipped  no .qlty/qlty.toml
qlty           skipped  runs only on the whole project
cassettes      skipped  no cassettes
escapes        passed   0.1s
==> 2 failed, 2 passed, 10 skipped in 1.6s
```

* The findings of a failed tool are errors, and those of an advisory tool are warnings. The exit status is the one of a text run.
* A failed tool with no finding to list prints what it printed, as in a text run.
* `-q` and `--verbose` change nothing in this format.
* Run umarell from the repository's root directory, so that the paths match the files of the pull request.
* GitHub shows at most 10 errors and 10 warnings per step. The log holds every line.
