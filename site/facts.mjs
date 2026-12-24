// Every string here must appear in README.md as written: `npm run build` fails, naming it, when one
// does not. Change README.md and this file together. No other kind of value goes in this file.

export const install = "gem install umarell";

export const gemfile = "gem 'umarell', require: false, group: %i[development test]";

export const bundleExec = "bundle install\nbundle exec umarell";

export const usage = "Usage: umarell [options] [target]";

export const options = [
  "-a, --autofix    Autofix violations (if supported)",
  "-m, --modified   Run on modified files",
  "-q, --quiet      Print only failing tools and the summary",
  "-f, --format FORMAT   Output format: text (default) or json",
  "-v, --version    Show version",
  "-h, --help       Show the options",
];

// Each item is README fragments the page joins with ": ".
export const requirements = [
  ["MRI 3.3+"],
  ["git, for `-m` and for the advisory database bundler-audit downloads"],
  ["bundler-audit needs a `Gemfile.lock`, and the run fails without one."],
  ["Brakeman is skipped on a project without an `app` folder."],
];

export const tools = {
  "bundler-audit": "[bundler-audit](https://github.com/rubysec/bundler-audit)",
  brakeman: "[brakeman](https://github.com/presidentbeef/brakeman)",
  rubocop: "[rubocop](https://github.com/rubocop/rubocop)",
  "erb-lint": "[erb-lint](https://github.com/Shopify/erb-lint)",
  reek: "[reek](https://github.com/troessner/reek)",
};

export const wikipedia = "https://en.wikipedia.org/wiki/Umarell";

export const sample = `$ umarell -m
~~~~~~~ [Umarell] bundler-audit: skipped (runs only on the whole project)
~~~~~~~ [Umarell] brakeman: skipped (runs only on the whole project)
~~~~~~~ [Umarell] Running rubocop
Inspecting 1 file
C

Offenses:

app/models/post.rb:11:55: C: [Correctable] Style/Sample: Use sample instead of shuffle.first.
    "#{@author.nil? ? 'Anonymous' : @author}, #{@tags.shuffle.first}"
                                                      ^^^^^^^^^^^^^

1 file inspected, 1 offense detected, 1 offense autocorrectable
~~~~~~~ [Umarell] rubocop run complete
~~~~~~~ [Umarell] erb_lint: skipped (no supported files)
~~~~~~~ [Umarell] Running reek
app/models/post.rb -- 1 warning:
  [11]:NilCheck: Post#byline performs a nil-check [https://github.com/troessner/reek/blob/v6.6.0/docs/Nil-Check.md]
~~~~~~~ [Umarell] reek run complete
~~~~~~~ [Umarell] bundler-audit: skipped (runs only on the whole project)
~~~~~~~ [Umarell] brakeman: skipped (runs only on the whole project)
~~~~~~~ [Umarell] rubocop: failed
~~~~~~~ [Umarell] erb_lint: skipped (no supported files)
~~~~~~~ [Umarell] reek: failed`;

export const ci = `- uses: ruby/setup-ruby@v1
  with:
    bundler-cache: true
- run: bundle exec umarell`;
