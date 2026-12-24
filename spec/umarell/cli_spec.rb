# frozen_string_literal: true

require 'json'
require 'tmpdir'

describe Umarell::CLI do
  let(:success) { Umarell::Result.new(status: 0, stdout: '', stderr: '') }

  it 'calls commands with arguments' do
    tools = [Umarell::Tool.new(name: 'a_command', options: ['-opt'])]
    request = Umarell::Request.new(files: %w[a_target another_target])
    command = instance_double(Umarell::Command, run: success)
    allow(Umarell::Command).to receive(:new).and_return(command)

    described_class.new(tools, instance_double(Umarell::Arguments, parse: request)).run

    expect(Umarell::Command).to have_received(:new).with('a_command', ['-opt', 'a_target', 'another_target'])
    expect(command).to have_received(:run)
  end

  it 'calls only supported tools with autofix option' do
    run_cli(Umarell::Request.new(project: 'a_target', autofix: true))

    expect(Umarell::Command).to have_received(:new)
      .with('rubocop', %w[--force-exclusion --only-recognized-file-types -a a_target])
    expect(Umarell::Command).to have_received(:new).with('erb_lint', ['--allow-no-files', '-a', 'a_target'])
    expect(Umarell::Command).to have_received(:new).with('reek', ['--force-exclusion', 'a_target'])
  end

  it 'does not autofix unless asked to' do
    run_cli(Umarell::Request.new(project: 'a_target'))

    expect(Umarell::Command).to have_received(:new)
      .with('rubocop', %w[--force-exclusion --only-recognized-file-types a_target])
    expect(Umarell::Command).to have_received(:new).with('erb_lint', ['--allow-no-files', 'a_target'])
  end

  it 'runs every tool on the project when no files are selected' do
    run_cli(Umarell::Request.new(project: 'an_app', rails: true))

    [
      ['bundler-audit', %w[check --update an_app]],
      ['brakeman', %w[-w2 -q --no-pager --no-summary an_app]],
      ['rubocop', %w[--force-exclusion --only-recognized-file-types an_app]],
      ['erb_lint', %w[--allow-no-files an_app]],
      ['reek', %w[--force-exclusion an_app]]
    ].each { |command| expect(Umarell::Command).to have_received(:new).with(*command).ordered }
  end

  it 'passes file tools only the selected files they support' do
    run_cli(Umarell::Request.new(rails: true, files: ['app/a.rb', 'app/views/a.html.erb', 'README.md']))

    expect(Umarell::Command).to have_received(:new)
      .with('rubocop', ['--force-exclusion', '--only-recognized-file-types',
                        'app/a.rb', 'app/views/a.html.erb', 'README.md'])
    expect(Umarell::Command).to have_received(:new).with('erb_lint', ['--allow-no-files', 'app/views/a.html.erb'])
    expect(Umarell::Command).to have_received(:new)
      .with('reek', ['--force-exclusion', 'app/a.rb', 'app/views/a.html.erb', 'README.md'])
  end

  it 'keeps a file name that starts with a dash from being read as an option' do
    run_cli(Umarell::Request.new(files: ['-r./a.rb']))

    expect(Umarell::Command).to have_received(:new).with('reek', ['--force-exclusion', './-r./a.rb'])
  end

  it 'skips the project tools when files are selected' do
    request = Umarell::Request.new(rails: true, files: ['app/a.rb', 'app/views/a.html.erb', 'README.md'])

    expect { run_cli(request) }.to output(
      /bundler-audit: skipped \(runs only on the whole project\).*brakeman: skipped \(runs only on the whole project\)/m
    ).to_stdout
    expect(Umarell::Command).not_to have_received(:new).with('bundler-audit', anything)
    expect(Umarell::Command).not_to have_received(:new).with('brakeman', anything)
  end

  it 'skips a tool when no selected file is supported' do
    status = nil

    expect { status = run_cli(Umarell::Request.new(files: ['README.md'])) }
      .to output(/erb_lint: skipped \(no supported files\)/).to_stdout
    expect(status).to eq(0)
    expect(Umarell::Command).not_to have_received(:new).with('erb_lint', anything)
  end

  it 'succeeds when every tool exits 0' do
    expect(run_cli(Umarell::Request.new(rails: true))).to eq(0)
  end

  it 'fails when a tool reports offenses and still runs the others' do
    expect(run_cli(Umarell::Request.new(rails: true), 'rubocop' => success.with(status: 1))).to eq(1)
    expect(Umarell::Command).to have_received(:new).with('reek', anything)
  end

  it 'skips brakeman when the project is not a Rails application' do
    status = nil

    expect { status = run_cli(Umarell::Request.new(rails: false)) }
      .to output(/brakeman: skipped \(not a Rails application: no app folder\)/).to_stdout
    expect(status).to eq(0)
    expect(Umarell::Command).not_to have_received(:new).with('brakeman', anything)
    expect(Umarell::Command).to have_received(:new).with('rubocop', anything)
  end

  it 'fails when brakeman reports warnings' do
    expect(run_cli(Umarell::Request.new(rails: true), 'brakeman' => success.with(status: 3))).to eq(1)
  end

  it 'runs no tool and says so when no file is modified' do
    status = nil

    expect { status = run_cli(Umarell::Request.new(modified: true)) }
      .to output("umarell: no modified files\n").to_stdout
    expect(status).to eq(0)
    expect(Umarell::Command).not_to have_received(:new)
  end

  it 'prints an empty JSON document when no file is modified and the format is json' do
    status = nil

    expect { status = run_cli(Umarell::Request.new(modified: true, format: :json)) }
      .to output(%({"version":"#{Umarell::VERSION}","tools":[],"offenses":[]}\n)).to_stdout
    expect(status).to eq(0)
  end

  it 'ends with one summary line per tool' do
    summary = <<~SUMMARY
      ~~~~~~~ [Umarell] bundler-audit: skipped (runs only on the whole project)
      ~~~~~~~ [Umarell] brakeman: skipped (not a Rails application: no app folder)
      ~~~~~~~ [Umarell] rubocop: failed
      ~~~~~~~ [Umarell] erb_lint: skipped (no supported files)
      ~~~~~~~ [Umarell] reek: passed
    SUMMARY

    expect { run_cli(Umarell::Request.new(files: ['README.md']), 'rubocop' => success.with(status: 1)) }
      .to output(end_with(summary)).to_stdout
  end

  it 'prints only failing tools when quiet' do
    request = Umarell::Request.new(rails: true, quiet: true)
    results = { 'rubocop' => success.with(status: 1, stdout: "a.rb:1 offense\n"),
                'reek' => success.with(stdout: "all good\n") }
    status = nil

    expect { status = run_cli(request, results) }
      .to output(/\A(?!.*all good).*rubocop: failed\na\.rb:1 offense\n/m).to_stdout
    expect(status).to eq(1)
  end

  context 'with JSON output' do
    let(:request) { Umarell::Request.new(rails: true, format: :json) }

    it 'prints one JSON document with the offenses of every tool' do
      results = { 'rubocop' => success.with(status: 1, stdout: File.read('spec/fixtures/rubocop.json')),
                  'reek' => success.with(status: 2, stdout: File.read('spec/fixtures/reek.json')) }

      expect(document_of(request, results)).to include(
        'offenses' => include(
          { 'tool' => 'rubocop', 'file' => 'a.rb', 'line' => 1, 'rule' => 'Style/Sample',
            'message' => 'Use `sample` instead of `shuffle.first`.' },
          { 'tool' => 'reek', 'file' => 'b.rb', 'line' => 3, 'rule' => 'NilCheck',
            'message' => 'A#m performs a nil-check' }
        ),
        'tools' => [
          { 'name' => 'bundler-audit', 'status' => 'passed' },
          { 'name' => 'brakeman', 'status' => 'passed' },
          { 'name' => 'rubocop', 'status' => 'failed' },
          { 'name' => 'erb_lint', 'status' => 'passed' },
          { 'name' => 'reek', 'status' => 'failed' }
        ]
      )
      expect(run_cli(request, results)).to eq(1)
    end

    it 'asks each tool for JSON' do
      run_cli(request)

      expect(Umarell::Command).to have_received(:new)
        .with('rubocop', %w[--force-exclusion --only-recognized-file-types --format json --no-display-cop-names ./])
      expect(Umarell::Command).to have_received(:new)
        .with('bundler-audit', %w[check --update --quiet --format json ./])
    end

    it 'reports a failed tool that produced no offenses with its output' do
      results = { 'reek' => success.with(status: 127, stderr: "umarell: reek: command not found\n") }

      expect(document_of(request, results).fetch('tools')).to include(
        { 'name' => 'reek', 'status' => 'failed', 'output' => "umarell: reek: command not found\n" }
      )
      expect(run_cli(request, results)).to eq(1)
    end

    it 'reports a failed tool that printed nothing with its exit status' do
      results = { 'bundler-audit' => success.with(status: 1) }

      expect(document_of(request, results).fetch('tools')).to include(
        { 'name' => 'bundler-audit', 'status' => 'failed', 'output' => 'exited with status 1 and printed nothing' }
      )
    end

    it 'lists skipped tools in the document' do
      expect(document_of(request.with(files: ['README.md'])).fetch('tools'))
        .to include({ 'name' => 'bundler-audit', 'status' => 'skipped' })
    end

    # The whole standard output of a run, parsed
    def document_of(request, results = {})
      output = StringIO.new
      allow($stdout).to receive(:write) { |*strings| output.write(*strings) }
      run_cli(request, results)
      JSON.parse(output.string)
    end
  end

  context 'with a project folder on disk' do
    around do |example|
      Dir.mktmpdir do |dir|
        saved = ENV.to_h
        ENV.update('HOME' => dir, 'XDG_CONFIG_HOME' => dir)
        Dir.chdir(dir) { example.run }
      ensure
        ENV.replace(saved)
      end
    end

    it 'leaves vendored gems out of what the file tools analyze' do
      %w[lib vendor/bundle vendor/engines .github].each { |folder| FileUtils.mkdir_p(folder) }
      %w[app.rb index.html.erb README.md .rubocop.yml].each { |file| FileUtils.touch(file) }

      run_cli(Umarell::Request.for('./'))

      expect(Umarell::Command).to have_received(:new)
        .with('reek', contain_exactly('--force-exclusion', './lib', './vendor/engines',
                                      './app.rb', './index.html.erb', './README.md'))
      expect(Umarell::Command).to have_received(:new)
        .with('erb_lint', contain_exactly('--allow-no-files', './lib', './vendor/engines', './index.html.erb'))
      expect(Umarell::Command).to have_received(:new)
        .with('rubocop', contain_exactly('--force-exclusion', '--only-recognized-file-types', './lib',
                                         './vendor/engines', './app.rb', './index.html.erb', './README.md'))
      expect(Umarell::Command).to have_received(:new).with('bundler-audit', %w[check --update ./])
    end

    it "runs rubocop with umarell's config when the project has none" do
      run_cli(Umarell::Request.new)

      expect(Umarell::Command).to have_received(:new)
        .with('rubocop', anything, environment: { 'XDG_CONFIG_HOME' => end_with('/config/ruby') })
    end

    it 'adds the Rails plugins for a Rails application' do
      run_cli(Umarell::Request.new(rails: true))

      expect(Umarell::Command).to have_received(:new)
        .with('rubocop', anything, environment: { 'XDG_CONFIG_HOME' => end_with('/config/rails') })
    end

    it "leaves a project's own RuboCop config alone" do
      FileUtils.touch('.rubocop.yml')

      run_cli(Umarell::Request.new)

      expect(Umarell::Command).to have_received(:new)
        .with('rubocop', %w[--force-exclusion --only-recognized-file-types ./])
    end
  end

  # Runs the CLI with every command replaced by a double; results maps a tool name to what its command returns
  def run_cli(request, results = {})
    allow(Umarell::Command).to receive(:new) do |name, *|
      instance_double(Umarell::Command, run: results.fetch(name, success))
    end
    described_class.new(Umarell::TOOLS, instance_double(Umarell::Arguments, parse: request)).run
  end
end
