# frozen_string_literal: true

require 'json'
require 'open3'
require 'rbconfig'
require 'tmpdir'

describe 'umarell executable' do
  let(:executable) { File.expand_path('../../exe/umarell', __dir__) }

  it 'prints its version' do
    output, status = Open3.capture2e(RbConfig.ruby, executable, '--version')

    expect(output).to eq("umarell: #{Umarell::VERSION}\n")
    expect(status).to be_success
  end

  context 'with the real tools on modified files' do
    let(:environment) { { 'HOME' => Dir.pwd, 'XDG_CONFIG_HOME' => nil, 'RUBOCOP_OPTS' => nil } }
    let(:code) { "begin\n  run\nrescue => e\n  puts e\nend\n" }

    around do |example|
      Dir.mktmpdir { |dir| Dir.chdir(dir) { example.run } }
    end

    before { system('git', 'init', '--quiet', exception: true) }

    it "uses umarell's RuboCop config only where the project has none" do
      FileUtils.mkdir_p('nested')
      File.write('a.rb', code)
      File.write('nested/b.rb', code)
      File.write('nested/.rubocop.yml', "AllCops:\n  DisabledByDefault: true\n")

      expect(rubocop_offenses).to include(['a.rb', 'Naming/RescuedExceptionsVariableName'])
      expect(rubocop_offenses.map(&:first)).not_to include('nested/b.rb')
    end

    it 'respects a config named in a .rubocop options file' do
      File.write('a.rb', code)
      File.write('mine.yml', "AllCops:\n  DisabledByDefault: true\nStyle/RescueStandardError:\n  Enabled: true\n")
      File.write('.rubocop', '--config mine.yml')

      expect(rubocop_offenses).to eq([['a.rb', 'Style/RescueStandardError']])
    end

    it 'reads JSON that is not ASCII in the C locale' do
      File.write('a.rb', %(puts "è"\n))

      expect(rubocop_offenses('LC_ALL' => 'C')).to include(['a.rb', 'Style/StringLiterals'])
    end

    it 'analyzes a modified file whose name is not ASCII in the C locale' do
      File.write('é.rb', code)

      output, = Open3.capture2e(environment.merge('LC_ALL' => 'C'), RbConfig.ruby, executable, '-m')

      expect(output.force_encoding(Encoding::UTF_8)).to include('é.rb:3:1: C: [Correctable] Style/RescueStandardError')
    end

    # The file and rule of each RuboCop offense in a JSON run
    def rubocop_offenses(extra = {})
      stdout, = Open3.capture3(environment.merge(extra), RbConfig.ruby, executable, '-m', '--format', 'json')
      JSON.parse(stdout.force_encoding(Encoding::UTF_8)).fetch('offenses')
          .select { |offense| offense['tool'] == 'rubocop' }.map { |offense| offense.values_at('file', 'rule') }
    end
  end

  context 'with a stub for every tool' do
    let(:bin) { File.expand_path('bin') }
    let(:environment) { { 'PATH' => bin, 'RUBYOPT' => nil, 'BUNDLER_SETUP' => nil } }

    around do |example|
      Dir.mktmpdir { |dir| Dir.chdir(dir) { example.run } }
    end

    it 'exits 1 when a tool reports offenses' do
      stub_tools('echo noise', 'rubocop' => 'echo noise; exit 1')

      output, status = Open3.capture2e(environment, RbConfig.ruby, executable)

      expect(status.exitstatus).to eq(1)
      expect(output).to include('noise', 'reek run complete')
    end

    it 'exits 0 when every tool passes' do
      stub_tools('exit 0')

      _output, status = Open3.capture2e(environment, RbConfig.ruby, executable)

      expect(status).to be_success
    end

    it 'prints no colour codes into a pipe' do
      stub_tools('exit 0')

      output, = Open3.capture2e(environment, RbConfig.ruby, executable)

      expect(output).to include('[Umarell] Running rubocop')
      expect(output).not_to include("\e[")
    end

    it 'prints nothing but the summary for passing tools with --quiet' do
      stub_tools('echo noise')

      output, = Open3.capture2e(environment, RbConfig.ruby, executable, '--quiet')

      expect(output).not_to include('noise')
      expect(output).to include('rubocop: passed')
    end

    it 'prints JSON and exits 1 with --format json' do
      stub_tools('exit 0', 'rubocop' => '/bin/cat "$UMARELL_FIXTURE"; exit 1')
      fixture = File.expand_path('../fixtures/rubocop.json', __dir__)

      stdout, _stderr, status = Open3.capture3(environment.merge('UMARELL_FIXTURE' => fixture),
                                               RbConfig.ruby, executable, '--format', 'json')

      expect(status.exitstatus).to eq(1)
      expect(JSON.parse(stdout).fetch('offenses').first.fetch('rule')).to eq('Style/FrozenStringLiteralComment')
    end

    # Makes the current directory a Rails application with a shell script standing in for each tool
    def stub_tools(default, scripts = {})
      FileUtils.mkdir_p(['app', bin])
      Umarell::TOOLS.map(&:name).each do |name|
        File.write(File.join(bin, name), "#!/bin/sh\n#{scripts.fetch(name, default)}\n", perm: 0o755)
      end
    end
  end
end
