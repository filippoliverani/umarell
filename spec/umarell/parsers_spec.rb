# frozen_string_literal: true

require 'json'

describe Umarell::Parsers do
  let(:missing_comment) do
    Umarell::Offense.new(tool: 'rubocop', file: 'a.rb', line: 1, rule: 'Style/FrozenStringLiteralComment',
                         message: 'Missing frozen string literal comment.')
  end

  it 'reads rubocop offenses' do
    sample = Umarell::Offense.new(tool: 'rubocop', file: 'a.rb', line: 1, rule: 'Style/Sample',
                                  message: 'Use `sample` instead of `shuffle.first`.')

    expect(described_class.rubocop(fixture('rubocop.json'))).to eq([missing_comment, sample])
  end

  it 'leaves out the offenses rubocop corrected' do
    document = JSON.parse(fixture('rubocop.json'))
    document.dig('files', 0, 'offenses', 1)['corrected'] = true

    expect(described_class.rubocop(JSON.generate(document))).to eq([missing_comment])
  end

  it 'reads erb_lint offenses' do
    expect(described_class.erb_lint(fixture('erb_lint.json'))).to eq(
      [Umarell::Offense.new(tool: 'erb_lint', file: 'a.html.erb', line: 3, rule: 'FinalNewline',
                            message: 'Missing a trailing newline at the end of the file.')]
    )
  end

  it 'reads erb_lint offenses after the lines its cache prints' do
    expect(described_class.erb_lint(fixture('erb_lint_cache.txt'))).to eq(
      [Umarell::Offense.new(tool: 'erb_lint', file: 'a.html.erb', line: 1, rule: 'FinalNewline',
                            message: 'Missing a trailing newline at the end of the file.')]
    )
  end

  it "reads herb-lint's offenses" do
    expect(described_class.herb_lint(fixture('herb_lint.json'))).to match(
      [have_attributes(tool: 'herb-lint', file: 'app/views/a.html.erb', line: 1, rule: 'parser-no-errors',
                       message: start_with("Opening tag `<div>` at (1:1) doesn't have a matching closing tag"))]
    )
  end

  it "reads jscpd's report, recorded with 5.5.0" do
    sides = [
      ['app/assets/stylesheets/a.css', '8 lines repeated in app/assets/stylesheets/c.css:1'],
      ['app/assets/stylesheets/c.css', '8 lines repeated in app/assets/stylesheets/a.css:1'],
      ['app/views/posts/_card.html.erb', '15 lines repeated in app/views/users/_new.html.erb:1'],
      ['app/views/users/_new.html.erb', '15 lines repeated in app/views/posts/_card.html.erb:1']
    ]

    expect(described_class.jscpd(fixture('jscpd.json'))).to eq(
      sides.map { |file, message| Umarell::Offense.new(tool: 'jscpd', file:, line: 1, rule: 'exact', message:) }
    )
  end

  it "reads npm audit's advisories" do
    offenses = described_class.npm_audit(fixture('npm_audit.json'))

    expect(offenses.size).to eq(6)
    expect(offenses).to include(
      Umarell::Offense.new(tool: 'npm-audit', file: 'package-lock.json', line: nil, rule: 'GHSA-xvch-5gv4-984h',
                           message: 'minimist >=1.0.0 <1.2.6: Prototype Pollution in minimist')
    )
  end

  it "reads no advisory from npm's error document" do
    expect(described_class.npm_audit('{"error":{"code":"ENOLOCK"}}')).to eq([])
  end

  it 'reads reek smells' do
    expect(described_class.reek(fixture('reek.json'))).to include(
      Umarell::Offense.new(tool: 'reek', file: 'b.rb', line: 3, rule: 'NilCheck', message: 'A#m performs a nil-check')
    )
  end

  it 'reads brakeman warnings' do
    expect(described_class.brakeman(fixture('brakeman.json')).first).to eq(
      Umarell::Offense.new(tool: 'brakeman', file: 'app/controllers/users_controller.rb', line: 3, rule: 'SQL',
                           message: 'Possible SQL injection')
    )
  end

  it 'reads bundler-audit advisories' do
    expect(described_class.bundler_audit(fixture('bundler_audit.json')).first).to eq(
      Umarell::Offense.new(tool: 'bundler-audit', file: 'Gemfile.lock', line: nil, rule: 'CVE-2018-16471',
                           message: 'rack 2.0.1: Possible XSS vulnerability in Rack')
    )
  end

  it 'reads trufflehog results without the secret' do
    offenses = described_class.trufflehog(fixture('trufflehog.json'))
    secret = JSON.parse(fixture('trufflehog.json')).fetch('Raw')

    expect(offenses).to eq(
      [Umarell::Offense.new(tool: 'trufflehog', file: 'deploy.pem', line: 1, rule: 'PrivateKey',
                            message: 'unverified secret: Private keys are used for securely connecting and ' \
                                     'authenticating to various systems and services. Exposure of private keys can ' \
                                     'lead to unauthorized access and data breaches.')]
    )
    expect(offenses.first.to_h.values.join(' ')).not_to include(secret[0, 20])
  end

  it 'reads shellcheck findings' do
    expect(described_class.shellcheck(fixture('shellcheck.json')).first).to eq(
      Umarell::Offense.new(tool: 'shellcheck', file: 'bin/clean.sh', line: 2, rule: 'SC2164',
                           message: "Use 'cd ... || exit' or 'cd ... || return' in case cd fails.")
    )
  end

  it 'reads hadolint findings' do
    expect(described_class.hadolint(fixture('hadolint.json')).first).to eq(
      Umarell::Offense.new(tool: 'hadolint', file: 'Dockerfile', line: 1, rule: 'DL3006',
                           message: 'Always tag the version of an image explicitly')
    )
  end

  it 'reads actionlint errors' do
    expect(described_class.actionlint(fixture('actionlint.json')).last).to eq(
      Umarell::Offense.new(tool: 'actionlint', file: '.github/workflows/ci.yml', line: 9, rule: 'expression',
                           message: 'property "ruby" is not defined in object type {}')
    )
  end

  it 'reads zizmor findings at the line of their primary location' do
    expect(described_class.zizmor(fixture('zizmor.json'))).to include(
      Umarell::Offense.new(tool: 'zizmor', file: '.github/workflows/ci.yml', line: 8, rule: 'template-injection',
                           message: 'code injection via template expansion: ' \
                                    'may expand into attacker-controllable code')
    )
  end

  it 'reads biome findings' do
    expect(described_class.biome(fixture('biome.json'))).to eq(
      [Umarell::Offense.new(tool: 'biome', file: 'app/javascript/a.js', line: 2, rule: 'lint/suspicious/noDoubleEquals',
                            message: 'Using == may be unsafe if you are relying on type coercion.'),
       Umarell::Offense.new(tool: 'biome', file: 'app/javascript/a.js', line: 2, rule: 'lint/suspicious/noDebugger',
                            message: 'This is an unexpected use of the debugger statement.'),
       Umarell::Offense.new(tool: 'biome', file: nil, line: nil, rule: 'fs/cantRead', message: 'Cannot read file.')]
    )
  end

  it 'reads Qlty smells with their effort' do
    smell = described_class.qlty_smells(fixture('qlty_smells.json')).last

    expect(smell).to have_attributes(
      offense: Umarell::Offense.new(tool: 'smells', file: 'lib/price.rb', line: 7, rule: 'nested-control-flow',
                                    message: 'Deeply nested control flow (level = 5)'),
      key: ['nested-control-flow', 'lib/price.rb', 'Deeply nested control flow (level = #)'], minutes: 15
    )
  end

  it 'reads a duplication with the places it repeats, keyed on the files it spans' do
    smell = described_class.qlty_smells(fixture('qlty_smells.json')).first

    expect(smell).to have_attributes(
      offense: Umarell::Offense.new(tool: 'smells', file: 'lib/invoice.rb', line: 1, rule: 'similar-code',
                                    message: 'Found 35 lines of similar code in 2 locations (mass = 322): ' \
                                             'lib/receipt.rb:1'),
      key: ['similar-code', ['lib/invoice.rb', 'lib/receipt.rb']], minutes: 110
    )
  end

  it "sums Qlty's complexity and lines over files, leaving directories out" do
    expect(described_class.qlty_metrics(fixture('qlty_metrics.json'))).to eq({ complexity: 71, lines: 83 })
  end

  it 'reads reek smells with the key that tells them apart' do
    expect(described_class.reek_smells(fixture('reek.json'))).to include(
      have_attributes(
        offense: Umarell::Offense.new(tool: 'smells', file: 'b.rb', line: 3, rule: 'NilCheck',
                                      message: 'A#m performs a nil-check'),
        key: ['NilCheck', 'b.rb', 'A#m performs a nil-check'], minutes: 0
      )
    )
  end

  it 'reads one offense per uncovered line from undercover' do
    expect(described_class.undercover(fixture('undercover.json'))).to include(
      Umarell::Offense.new(tool: 'coverage', file: 'lib/tally.rb', line: 17, rule: 'uncovered',
                           message: 'instance method average, coverage: 0.0%'),
      Umarell::Offense.new(tool: 'coverage', file: 'lib/tally.rb', line: 22, rule: 'uncovered',
                           message: 'block block (number), coverage: 50.0%')
    )
  end

  it "reads one offense per uncovered branch, at the branch's line" do
    offenses = described_class.undercover(fixture('undercover.json'))

    expect(offenses.select { |offense| offense.message.include?(' size,') }).to eq(
      [Umarell::Offense.new(tool: 'coverage', file: 'lib/tally.rb', line: 11, rule: 'uncovered',
                            message: 'instance method size, coverage: 0.0%')]
    )
  end

  def fixture(name)
    File.read(File.expand_path("../fixtures/#{name}", __dir__))
  end
end
