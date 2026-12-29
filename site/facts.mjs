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
    -f, --format FORMAT  Output format: text (default), json, github or compact
    -v, --version        Show version
    -h, --help           Show this help

Tools:
    bundler-audit, brakeman, rubocop, erb_lint, reek, trufflehog
    shellcheck, hadolint, actionlint, zizmor, biome, herb-lint
    npm-audit, smells, qlty, jscpd, cassettes, escapes
    npm-lockfile, specs

Commands, each with its own --help:
    umarell coverage     Fail when no spec ran a changed line
    umarell mutations    List the changes no spec notices`;

// Each item is README fragments the page joins with ": ".
export const requirements = [
  ["MRI 3.3+"],
  ["git, for `-m`, `--changed`, the subcommands, trufflehog, shellcheck, hadolint, biome, herb-lint, jscpd, `smells`, `cassettes`, `escapes`, brakeman's comparison with the base and the advisory database bundler-audit downloads"],
  ["Every external binary is optional. Umarell skips a tool whose binary is missing and prints the link to its install page."],
  ["biome 2.3.0 or newer, and 2.4.0 or newer to check SCSS files"],
  ["jscpd 5.5.0 or newer"],
  ["`npm`, for `npm-audit`"],
  ["a `.qlty/qlty.toml` in the project, for `smells` and `qlty`"],
  ["a network connection, for bundler-audit and `npm-audit`"],
  ["bundler-audit needs a `Gemfile.lock`, and a run on the whole project fails without one."],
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
  biome: "[biome](https://biomejs.dev)",
  "herb-lint": "[herb-lint](https://herb-tools.dev/projects/linter)",
  "npm-audit": "[npm-audit](https://docs.npmjs.com/cli/commands/npm-audit)",
  smells: "[smells](https://github.com/qltysh/qlty)",
  qlty: "[qlty](https://github.com/qltysh/qlty)",
  jscpd: "[jscpd](https://jscpd.dev)",
  cassettes: "`cassettes`",
  escapes: "`escapes`",
  "npm-lockfile": "`npm-lockfile`",
  specs: "`specs`",
};

export const wikipedia = "https://en.wikipedia.org/wiki/Umarell";

export const sample = `$ umarell -m
==> Running 20 tools

==> rubocop: failed in 1.5s
Inspecting 1 file
C

Offenses:

app/models/post.rb:11:52: C: [Correctable] Style/Sample: Use sample instead of shuffle.first.
    "#{anonymous ? 'Anonymous' : @author}, #{@tags.shuffle.first}"
                                                   ^^^^^^^^^^^^^

1 file inspected, 1 offense detected, 1 offense autocorrectable

==> reek: failed in 1.0s
app/models/post.rb -- 1 warning:
  [11]:ControlParameter: Post#byline is controlled by argument 'anonymous' [https://github.com/troessner/reek/blob/v6.6.0/docs/Control-Parameter.md]

bundler-audit  skipped  Gemfile.lock is not among the selected files
brakeman       passed   0.4s
rubocop        failed   1.5s
erb_lint       skipped  no supported files
reek           failed   1.0s
trufflehog     passed   0.9s
shellcheck     skipped  no supported files
hadolint       skipped  no supported files
actionlint     skipped  no supported files
zizmor         skipped  no supported files
biome          skipped  no supported files
herb-lint      skipped  no supported files
npm-audit      skipped  no package-lock.json
smells         skipped  no .qlty/qlty.toml
qlty           skipped  no limit set in .umarell.yml
jscpd          skipped  no supported files
cassettes      skipped  no cassettes
escapes        passed   0.1s
npm-lockfile   skipped  no package-lock.json
specs          passed   0.0s
==> 2 failed, 4 passed, 14 skipped in 1.6s`;

export const ci = `- uses: ruby/setup-ruby@v1
  with:
    bundler-cache: true
- run: bundle exec umarell`;

export const agentRun = "bundle exec umarell -m --format json";

export const failOnEscapes = `escapes:
  advisory: false`;
