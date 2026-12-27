// Every string here must appear in README.md as written: `npm run build` fails, naming it, when one
// does not. Change README.md and this file together. No other kind of value goes in this file.

export const install = "gem install umarell";

export const gemfile = "gem 'umarell', require: false, group: %i[development test]";

export const bundleExec = "bundle install\nbundle exec umarell";

export const help = `Usage: umarell [options] [target ...]

Options:
    -a, --autofix        Autofix violations (if supported)
    -m, --modified       Run on modified files
    -c, --changed        Run on the files changed since the base
        --base REF       Compare with REF instead of the default branch
        --only TOOLS     Run only these tools (comma separated)
        --except TOOLS   Run all but these tools (comma separated)
        --strict         Fail when an external tool is not installed
    -q, --quiet          Print only failing tools and the summary
        --verbose        Print the output of passing tools too
    -f, --format FORMAT  Output format: text (default), json or github
    -v, --version        Show version
    -h, --help           Show this help

Tools:
    bundler-audit, brakeman, rubocop, erb_lint, reek, trufflehog
    shellcheck, hadolint, actionlint, zizmor, smells, qlty
    cassettes, escapes

Commands, each with its own --help:
    umarell coverage     Fail when no spec ran a changed line
    umarell mutations    List the changes no spec notices`;

// Each item is README fragments the page joins with ": ".
export const requirements = [
  ["MRI 3.3+"],
  ["git, for `-m`, `--changed`, the subcommands, trufflehog, shellcheck, hadolint, `smells`, `cassettes`, `escapes` and the advisory database bundler-audit downloads"],
  ["Every external binary is optional. Umarell skips a tool whose binary is missing and prints the link to its install page."],
  ["a `.qlty/qlty.toml` in the project, for `smells` and `qlty`"],
  ["bundler-audit needs a `Gemfile.lock`, and the run fails without one."],
  ["Brakeman is skipped on a project without an `app` folder."],
];

export const tools = {
  "bundler-audit": "[bundler-audit](https://github.com/rubysec/bundler-audit)",
  brakeman: "[brakeman](https://github.com/presidentbeef/brakeman)",
  rubocop: "[rubocop](https://github.com/rubocop/rubocop)",
  "erb-lint": "[erb-lint](https://github.com/Shopify/erb-lint)",
  reek: "[reek](https://github.com/troessner/reek)",
  trufflehog: "[trufflehog](https://github.com/trufflesecurity/trufflehog)",
  shellcheck: "[shellcheck](https://github.com/koalaman/shellcheck)",
  hadolint: "[hadolint](https://github.com/hadolint/hadolint)",
  actionlint: "[actionlint](https://github.com/rhysd/actionlint)",
  zizmor: "[zizmor](https://github.com/zizmorcore/zizmor)",
  smells: "[smells](https://github.com/qltysh/qlty)",
  qlty: "[qlty](https://github.com/qltysh/qlty)",
  cassettes: "`cassettes`",
  escapes: "`escapes`",
};

export const wikipedia = "https://en.wikipedia.org/wiki/Umarell";

export const sample = `$ umarell -m
~~~~~~~ [Umarell] Running 14 tools

~~~~~~~ [Umarell] rubocop: failed in 1.5s
Inspecting 1 file
C

Offenses:

app/models/post.rb:11:55: C: [Correctable] Style/Sample: Use sample instead of shuffle.first.
    "#{@author.nil? ? 'Anonymous' : @author}, #{@tags.shuffle.first}"
                                                      ^^^^^^^^^^^^^

1 file inspected, 1 offense detected, 1 offense autocorrectable

~~~~~~~ [Umarell] reek: failed in 1.0s
app/models/post.rb -- 1 warning:
  [11]:NilCheck: Post#byline performs a nil-check [https://github.com/troessner/reek/blob/v6.6.0/docs/Nil-Check.md]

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
~~~~~~~ [Umarell] 2 failed, 2 passed, 10 skipped in 1.6s`;

export const ci = `- uses: ruby/setup-ruby@v1
  with:
    bundler-cache: true
- run: bundle exec umarell`;
