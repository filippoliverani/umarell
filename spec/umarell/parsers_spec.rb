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

  def fixture(name)
    File.read(File.expand_path("../fixtures/#{name}", __dir__))
  end
end
