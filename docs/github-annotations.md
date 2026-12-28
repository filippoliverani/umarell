# GitHub annotations

`--format github` prints each finding as a GitHub Actions [workflow command](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-commands), which GitHub shows as an annotation on the pull request's diff. For the run in [Sample output](../README.md#sample-output) it prints this, between the opening line and the summary of a text run:

```
==> rubocop: failed in 1.5s
::error file=app/models/post.rb,line=11,title=Style/Sample::Use `sample` instead of `shuffle.first`.

==> reek: failed in 1.0s
::error file=app/models/post.rb,line=11,title=ControlParameter::Post#byline is controlled by argument 'anonymous'
```

* The findings of a failed tool are errors, and those of an advisory tool are warnings. The exit status is the one of a text run.
* A failed tool with no finding to list prints what it printed, as in a text run.
* `-q` and `--verbose` change nothing in this format.
* Run umarell from the repository's root directory, so that the paths match the files of the pull request.
* GitHub shows at most 10 errors and 10 warnings per step. The log holds every line.
