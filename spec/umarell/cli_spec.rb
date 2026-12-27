# frozen_string_literal: true

require 'json'
require 'tmpdir'

describe Umarell::CLI do
  let(:success) { Umarell::Result.new(status: 0, stdout: '', stderr: '') }

  before do
    allow(Umarell::Command).to receive(:installed?).and_return(true)
    allow(Umarell::Clock).to receive(:now).and_return(0.0)
  end

  around do |example|
    Dir.mktmpdir do |dir|
      saved = ENV.to_h
      ENV.update('HOME' => dir, 'XDG_CONFIG_HOME' => dir)
      FileUtils.touch(File.join(dir, '.rubocop.yml'))
      Dir.chdir(dir) { example.run }
    ensure
      ENV.replace(saved)
    end
  end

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
    ].each { |command| expect(Umarell::Command).to have_received(:new).with(*command) }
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

    expect { status = run_cli(Umarell::Request.new(selection: :modified)) }
      .to output("umarell: no modified files\n").to_stdout
    expect(status).to eq(0)
    expect(Umarell::Command).not_to have_received(:new)
  end

  it 'prints an empty JSON document when no file is modified and the format is json' do
    status = nil

    expect { status = run_cli(Umarell::Request.new(selection: :modified, format: :json)) }
      .to output(%({"version":"#{Umarell::VERSION}","tools":[],"offenses":[]}\n)).to_stdout
    expect(status).to eq(0)
  end

  it 'ends with one summary line per tool and the totals' do
    summary = <<~SUMMARY
      ~~~~~~~ [Umarell] bundler-audit: skipped (runs only on the whole project)
      ~~~~~~~ [Umarell] brakeman: skipped (not a Rails application: no app folder)
      ~~~~~~~ [Umarell] rubocop: failed in 0.0s
      ~~~~~~~ [Umarell] erb_lint: skipped (no supported files)
      ~~~~~~~ [Umarell] reek: passed in 0.0s
      ~~~~~~~ [Umarell] trufflehog: passed in 0.0s
      ~~~~~~~ [Umarell] shellcheck: skipped (no supported files)
      ~~~~~~~ [Umarell] hadolint: skipped (no supported files)
      ~~~~~~~ [Umarell] actionlint: skipped (no supported files)
      ~~~~~~~ [Umarell] zizmor: skipped (no supported files)
      ~~~~~~~ [Umarell] smells: skipped (no .qlty/qlty.toml)
      ~~~~~~~ [Umarell] qlty: skipped (runs only on the whole project)
      ~~~~~~~ [Umarell] 1 failed, 2 passed, 9 skipped in 0.0s
    SUMMARY

    expect { run_cli(Umarell::Request.new(files: ['README.md']), 'rubocop' => success.with(status: 1)) }
      .to output(end_with(summary)).to_stdout
  end

  it 'prints nothing for a tool that passed' do
    tools = [Umarell::Tool.new(name: 'a_command'), Umarell::Tool.new(name: 'another_command')]

    expect { run_cli(Umarell::Request.new, { 'a_command' => success.with(stdout: "a.rb:1\n") }, tools) }
      .to output(<<~OUTPUT).to_stdout
        ~~~~~~~ [Umarell] Running 2 tools

        ~~~~~~~ [Umarell] a_command: passed in 0.0s
        ~~~~~~~ [Umarell] another_command: passed in 0.0s
        ~~~~~~~ [Umarell] 2 passed in 0.0s
      OUTPUT
  end

  it "prints a passing tool's output under its line with --verbose" do
    tools = [Umarell::Tool.new(name: 'a_command'), Umarell::Tool.new(name: 'another_command')]

    expect { run_cli(Umarell::Request.new(verbose: true), { 'a_command' => success.with(stdout: "a.rb:1\n") }, tools) }
      .to output(<<~OUTPUT).to_stdout
        ~~~~~~~ [Umarell] Running 2 tools

        ~~~~~~~ [Umarell] a_command: passed in 0.0s
        a.rb:1

        ~~~~~~~ [Umarell] a_command: passed in 0.0s
        ~~~~~~~ [Umarell] another_command: passed in 0.0s
        ~~~~~~~ [Umarell] 2 passed in 0.0s
      OUTPUT
  end

  it 'shows the seconds each tool and the whole run took' do
    tools = [Umarell::Tool.new(name: 'a_command'), Umarell::Tool.new(name: 'another_command')]
    results = { 'a_command' => success.with(status: 1, stdout: "a.rb:1\n") }
    allow(Umarell::Clock).to receive(:now).and_return(0.0, 1.0, 2.5, 3.0, 3.5, 4.5)

    expect { run_cli(Umarell::Request.new(autofix: true), results, tools) }.to output(end_with(<<~SUMMARY)).to_stdout
      ~~~~~~~ [Umarell] a_command: failed in 1.5s
      ~~~~~~~ [Umarell] another_command: passed in 0.5s
      ~~~~~~~ [Umarell] 1 failed, 1 passed in 4.5s
    SUMMARY
  end

  it 'says why a tool failed when it printed nothing' do
    tools = [Umarell::Tool.new(name: 'a_command')]

    expect { run_cli(Umarell::Request.new, { 'a_command' => success.with(status: 3) }, tools) }
      .to output(<<~OUTPUT).to_stdout
        ~~~~~~~ [Umarell] Running a_command

        ~~~~~~~ [Umarell] a_command: failed in 0.0s
        exited with status 3 and printed nothing

        ~~~~~~~ [Umarell] a_command: failed in 0.0s
      OUTPUT
  end

  it 'runs the tools at the same time and prints their output in table order' do
    reek_ran = Queue.new
    results = {
      'rubocop' => ->(*) { success.with(stdout: reek_ran.pop(timeout: 5) ? "met reek\n" : "ran alone\n") },
      'reek' => lambda do |*|
        reek_ran << true
        success.with(stdout: "met rubocop\n")
      end
    }

    expect { run_cli(Umarell::Request.new(verbose: true), results) }
      .to output(/rubocop: passed in 0\.0s\nmet reek\n.*reek: passed in 0\.0s\nmet rubocop\n/m).to_stdout
  end

  it 'runs the tools one after another with autofix' do
    events = []
    result = lambda do |*|
      events << :start
      sleep 0.01
      events << :finish
      success
    end

    run_cli(Umarell::Request.new(autofix: true), { 'rubocop' => result, 'reek' => result })

    expect(events).to eq(%i[start finish start finish])
  end

  it 'prints only failing tools when quiet' do
    request = Umarell::Request.new(rails: true, quiet: true)
    results = { 'rubocop' => success.with(status: 1, stdout: "a.rb:1 offense\n"),
                'reek' => success.with(stdout: "all good\n") }
    status = nil

    expect { status = run_cli(request, results) }
      .to output(/\A(?!.*(Running|all good)).*rubocop: failed in 0\.0s\na\.rb:1 offense\n/m).to_stdout
    expect(status).to eq(1)
  end

  context 'with an advisory tool that has findings' do
    let(:tools) do
      offense = Umarell::Offense.new(tool: 'an_advisory', file: 'a.rb', line: 1, rule: 'Smell', message: 'smells')
      result = success.with(stdout: "a.rb:1 smells\n", offenses: [offense])
      [Umarell::Tool.new(name: 'an_advisory', advisory: true, analysis: ->(*) { [result] })]
    end

    it 'reports advisory findings without failing' do
      status = nil

      expect { status = run_cli(Umarell::Request.new, {}, tools) }
        .to output(/^a\.rb:1 smells\n.*an_advisory: advisory in 0\.0s\n\z/m).to_stdout
      expect(status).to eq(0)
    end

    it 'lists an advisory tool in the JSON document' do
      status = nil

      expect(document { status = run_cli(Umarell::Request.new(format: :json), {}, tools) }).to include(
        'tools' => [{ 'name' => 'an_advisory', 'status' => 'advisory', 'seconds' => 0.0 }],
        'offenses' => [{ 'tool' => 'an_advisory', 'file' => 'a.rb', 'line' => 1, 'rule' => 'Smell',
                         'message' => 'smells' }]
      )
      expect(status).to eq(0)
    end

    it 'prints advisory findings when quiet' do
      expect { run_cli(Umarell::Request.new(quiet: true), {}, tools) }
        .to output(/an_advisory: advisory in 0\.0s\na\.rb:1 smells\n/).to_stdout
    end
  end

  context 'with a selection of tools' do
    it 'runs only the tools --only names' do
      expect { run_cli(Umarell::Request.new(only: ['reek'])) }
        .to output(/\A.*Running reek\n\n.*reek: passed in 0\.0s\n\z/).to_stdout
      expect(Umarell::Command).to have_received(:new).with('reek', anything)
      expect(Umarell::Command).not_to have_received(:new).with('rubocop', anything)
    end

    it 'leaves out the tools --except names' do
      expect { run_cli(Umarell::Request.new(except: ['reek'])) }
        .to output(/\A(?!.*reek).*rubocop: passed/m).to_stdout
      expect(Umarell::Command).to have_received(:new).with('rubocop', anything)
      expect(Umarell::Command).not_to have_received(:new).with('reek', anything)
    end

    it 'aborts on an unknown tool given to --only' do
      expect { run_cli(Umarell::Request.new(only: %w[reek nope])) }.to abort_with(/unknown tool: nope/)
      expect(Umarell::Command).not_to have_received(:new)
    end

    it 'names the closest tool to a mistyped one' do
      expect { run_cli(Umarell::Request.new(only: %w[rubocp nope])) }
        .to abort_with("umarell: unknown tool: rubocp (did you mean rubocop?), nope, see 'umarell --help'\n")
    end

    it 'aborts on an unknown tool given to --except' do
      expect { run_cli(Umarell::Request.new(except: ['nope'])) }.to abort_with(/unknown tool: nope/)
      expect(Umarell::Command).not_to have_received(:new)
    end

    it 'aborts when --only and --except are both given' do
      expect { run_cli(Umarell::Request.new(only: ['reek'], except: ['rubocop'])) }
        .to abort_with(/--only and --except cannot be used together/)
      expect(Umarell::Command).not_to have_received(:new)
    end
  end

  context 'with a selection of files' do
    it 'runs the file tools on every selected target' do
      run_cli(Umarell::Request.new(files: ['a.rb', 'lib/b.rb'], selection: :targets))

      expect(Umarell::Command).to have_received(:new)
        .with('rubocop', %w[--force-exclusion --only-recognized-file-types a.rb lib/b.rb])
      expect(Umarell::Command).not_to have_received(:new).with('bundler-audit', anything)
    end

    it 'runs the file tools on the changed files' do
      run_cli(Umarell::Request.new(files: ['a.rb'], selection: :changed))

      expect(Umarell::Command).to have_received(:new)
        .with('rubocop', %w[--force-exclusion --only-recognized-file-types a.rb])
      expect(Umarell::Command).not_to have_received(:new).with('bundler-audit', anything)
    end

    it 'says so and runs no tool when nothing changed' do
      expect { run_cli(Umarell::Request.new(selection: :changed)) }.to output("umarell: no changed files\n").to_stdout
      expect(Umarell::Command).not_to have_received(:new)
    end

    it 'runs the file tools on the files changed since --base' do
      init_repository
      commit_all
      git('checkout', '--quiet', '-b', 'parent')
      write_files('parent.rb' => '')
      commit_all
      git('checkout', '--quiet', '-b', 'child')
      write_files('child.rb' => '')
      stub_const('ARGV', %w[--changed --base parent --only reek])
      allow(Umarell::Command).to receive(:new) { command_returning(success) }

      described_class.start

      expect(Umarell::Command).to have_received(:new).once.with('reek', %w[--force-exclusion child.rb])
    end

    it 'keeps --base from scoping a run without --changed' do
      run_cli(Umarell::Request.new(base: 'a_parent'))

      expect(Umarell::Command).to have_received(:new).with('bundler-audit', %w[check --update ./])
    end
  end

  context 'with JSON output' do
    let(:request) { Umarell::Request.new(rails: true, format: :json) }

    it 'prints one JSON document with the offenses of every tool' do
      results = { 'rubocop' => success.with(status: 1, stdout: fixture('rubocop.json')),
                  'reek' => success.with(status: 2, stdout: fixture('reek.json')) }

      expect(document_of(request, results)).to include(
        'offenses' => include(
          { 'tool' => 'rubocop', 'file' => 'a.rb', 'line' => 1, 'rule' => 'Style/Sample',
            'message' => 'Use `sample` instead of `shuffle.first`.' },
          { 'tool' => 'reek', 'file' => 'b.rb', 'line' => 3, 'rule' => 'NilCheck',
            'message' => 'A#m performs a nil-check' }
        ),
        'tools' => [
          { 'name' => 'bundler-audit', 'status' => 'passed', 'seconds' => 0.0 },
          { 'name' => 'brakeman', 'status' => 'passed', 'seconds' => 0.0 },
          { 'name' => 'rubocop', 'status' => 'failed', 'seconds' => 0.0 },
          { 'name' => 'erb_lint', 'status' => 'passed', 'seconds' => 0.0 },
          { 'name' => 'reek', 'status' => 'failed', 'seconds' => 0.0 },
          { 'name' => 'trufflehog', 'status' => 'skipped' },
          { 'name' => 'shellcheck', 'status' => 'skipped' },
          { 'name' => 'hadolint', 'status' => 'skipped' },
          { 'name' => 'actionlint', 'status' => 'skipped' },
          { 'name' => 'zizmor', 'status' => 'skipped' },
          { 'name' => 'smells', 'status' => 'skipped' },
          { 'name' => 'qlty', 'status' => 'skipped' }
        ]
      )
      expect(run_cli(request, results)).to eq(1)
    end

    it 'puts the seconds of each tool that ran in the JSON document' do
      tools = [Umarell::Tool.new(name: 'a_command'), Umarell::Tool.new(name: 'another_command')]
      allow(Umarell::Clock).to receive(:now).and_return(0.0, 1.26, 2.0, 2.5)

      expect(document { run_cli(Umarell::Request.new(autofix: true, format: :json), {}, tools) }.fetch('tools')).to eq(
        [{ 'name' => 'a_command', 'status' => 'passed', 'seconds' => 1.3 },
         { 'name' => 'another_command', 'status' => 'passed', 'seconds' => 0.5 }]
      )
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
        { 'name' => 'reek', 'status' => 'failed', 'seconds' => 0.0, 'output' => "umarell: reek: command not found\n" }
      )
      expect(run_cli(request, results)).to eq(1)
    end

    it 'reports a failed tool that printed nothing with its exit status' do
      results = { 'bundler-audit' => success.with(status: 1) }

      expect(document_of(request, results).fetch('tools')).to include(
        { 'name' => 'bundler-audit', 'status' => 'failed', 'seconds' => 0.0,
          'output' => 'exited with status 1 and printed nothing' }
      )
    end

    it 'lists skipped tools in the document' do
      expect(document_of(request.with(files: ['README.md'])).fetch('tools'))
        .to include({ 'name' => 'bundler-audit', 'status' => 'skipped' })
    end

    def document_of(request, results = {})
      document { run_cli(request, results) }
    end
  end

  context 'with GitHub annotations' do
    let(:request) { Umarell::Request.new(rails: true, format: :github) }

    it 'prints one annotation per offense, then the summary' do
      results = { 'rubocop' => success.with(status: 1, stdout: fixture('rubocop.json')),
                  'reek' => success.with(status: 2, stdout: fixture('reek.json')) }
      status = nil

      expect { status = run_cli(request, results) }.to output(
        include("~~~~~~~ [Umarell] rubocop: failed in 0.0s\n" \
                '::error file=a.rb,line=1,title=Style/FrozenStringLiteralComment::' \
                "Missing frozen string literal comment.\n" \
                "::error file=a.rb,line=1,title=Style/Sample::Use `sample` instead of `shuffle.first`.\n",
                "~~~~~~~ [Umarell] reek: failed in 0.0s\n",
                "\n::error file=b.rb,line=3,title=NilCheck::A#m performs a nil-check\n")
          .and(end_with("~~~~~~~ [Umarell] 2 failed, 3 passed, 7 skipped in 0.0s\n"))
      ).to_stdout
      expect(status).to eq(1)
      expect(Umarell::Command).to have_received(:new)
        .with('rubocop', %w[--force-exclusion --only-recognized-file-types --format json --no-display-cop-names ./])
    end

    it 'escapes what a workflow command cannot hold and warns for an advisory tool' do
      offense = Umarell::Offense.new(tool: 'an_advisory', file: './a,b.rb', line: nil, rule: 'A:Rule',
                                     message: "50% of\nit")
      tools = [Umarell::Tool.new(name: 'an_advisory', advisory: true,
                                 analysis: ->(*) { [success.with(offenses: [offense])] })]
      status = nil

      expect { status = run_cli(request, {}, tools) }
        .to output(/^::warning file=a%2Cb\.rb,title=A%3ARule::50%25 of%0Ait$/).to_stdout
      expect(status).to eq(0)
    end

    it 'prints what a failed tool printed when it has no offense to annotate' do
      results = { 'reek' => success.with(status: 127, stderr: "umarell: reek: command not found\n") }

      expect { run_cli(request, results) }.to output(
        /\A(?!.*^::).*reek: failed in 0\.0s\numarell: reek: command not found\n/m
      ).to_stdout
    end
  end

  context 'with an external tool that is not installed' do
    before { allow(Umarell::Command).to receive(:installed?) { |name| name != 'shellcheck' } }

    let(:selection) { { files: ['a_script'], selection: :targets, only: ['shellcheck'] } }

    it 'skips it and links its install page' do
      write_files('a_script' => "#!/bin/sh\n")
      status = nil

      expect { status = run_cli(Umarell::Request.new(**selection)) }.to output(
        /shellcheck: skipped \(shellcheck is not installed: #{Regexp.escape('https://github.com/koalaman/shellcheck#installing')}\)/
      ).to_stdout
      expect(status).to eq(0)
      expect(Umarell::Command).not_to have_received(:new)
    end

    it 'fails it when strict' do
      write_files('a_script' => "#!/bin/sh\n")
      status = nil

      expect(document { status = run_cli(Umarell::Request.new(**selection, strict: true, format: :json)) }).to include(
        'tools' => [{ 'name' => 'shellcheck', 'status' => 'failed', 'seconds' => 0.0,
                      'output' => 'umarell: shellcheck is not installed: ' \
                                  "https://github.com/koalaman/shellcheck#installing\n" }]
      )
      expect(status).to eq(1)
    end

    it 'skips it when it has nothing to check, even when strict' do
      write_files('a.rb' => "puts 1\n")
      status = nil

      expect { status = run_cli(Umarell::Request.new(**selection, files: ['a.rb'], strict: true)) }
        .to output(/shellcheck: skipped \(no supported files\)/).to_stdout
      expect(status).to eq(0)
    end
  end

  context 'with a git repository' do
    before { init_repository }

    it 'scans the changed files for secrets on a whole-project run' do
      write_files('committed.rb' => '')
      commit_all
      write_files('new.rb' => '')

      run_cli(Umarell::Request.new)

      expect(Umarell::Command).to have_received(:new).with(
        'trufflehog',
        %w[filesystem --fail --fail-on-scan-errors --results=verified,unknown --no-update --json new.rb], chdir: './'
      )
    end

    it 'skips trufflehog when nothing changed' do
      commit_all

      expect { run_cli(Umarell::Request.new) }.to output(/trufflehog: skipped \(no changed files\)/).to_stdout
    end

    it 'runs shellcheck on the tracked shell scripts of the project' do
      write_files('bin/greet' => "#!/usr/bin/env bash\n", 'a.rb' => "#!/usr/bin/env ruby\n")
      commit_all

      run_cli(Umarell::Request.new)

      expect(Umarell::Command).to have_received(:new).with('shellcheck', ['bin/greet'], chdir: './')
    end

    it 'leaves a file that only quotes a shebang out of shellcheck' do
      write_files('bin/greet' => "#!/bin/sh\n", 'README.md' => "# Greet\n\n```\n#!/bin/bash\n```\n")
      commit_all

      run_cli(Umarell::Request.new)

      expect(Umarell::Command).to have_received(:new).with('shellcheck', ['bin/greet'], chdir: './')
    end

    it 'skips shellcheck when the project has no shell script' do
      write_files('a.rb' => '')
      commit_all

      expect { run_cli(Umarell::Request.new(strict: true)) }
        .to output(/shellcheck: skipped \(no supported files\)/).to_stdout
    end

    it 'runs hadolint on the tracked Dockerfiles' do
      write_files('Dockerfile' => '', 'Dockerfile.dev' => '', 'docker/notes.md' => '')
      commit_all

      run_cli(Umarell::Request.new)

      expect(Umarell::Command).to have_received(:new).with('hadolint', %w[Dockerfile Dockerfile.dev], chdir: './')
    end

    it 'leaves the ignore file of a Dockerfile out of hadolint' do
      write_files('Dockerfile' => '', 'Dockerfile.dockerignore' => '')
      commit_all

      run_cli(Umarell::Request.new)
      run_cli(Umarell::Request.new(files: %w[Dockerfile Dockerfile.dockerignore], selection: :targets))

      expect(Umarell::Command).to have_received(:new).with('hadolint', ['Dockerfile'], chdir: './').twice
    end
  end

  context 'with the selected files on disk' do
    it 'scans them for secrets' do
      run_cli(Umarell::Request.new(files: ['a.rb'], selection: :targets))

      expect(Umarell::Command).to have_received(:new).with(
        'trufflehog', %w[filesystem --fail --fail-on-scan-errors --results=verified,unknown --no-update --json a.rb],
        chdir: './'
      )
    end

    it 'says where a secret is without printing it' do
      found = success.with(status: 183, stdout: fixture('trufflehog.json'), stderr: "finished scanning\n")
      request = Umarell::Request.new(files: ['deploy.pem'], selection: :targets, only: ['trufflehog'])
      status = nil

      expect { status = run_cli(request, 'trufflehog' => found) }.to output(
        /trufflehog: failed in 0\.0s\ndeploy\.pem:1: \(PrivateKey\) unverified secret: ((?!BEGIN RSA).)*\z/m
      ).to_stdout
      expect(status).to eq(1)
    end

    it 'prints why trufflehog could not scan' do
      broken = success.with(status: 1, stderr: "error running scan\n")
      request = Umarell::Request.new(files: ['a.rb'], selection: :targets, only: ['trufflehog'])

      expect { run_cli(request, 'trufflehog' => broken) }
        .to output(/trufflehog: failed in 0\.0s\nerror running scan\n/).to_stdout
    end

    it 'hands shellcheck only the shell scripts' do
      write_files('bin/greet' => "#!/bin/sh\n", 'a.rb' => "puts 1\n")

      run_cli(Umarell::Request.new(files: ['bin/greet', 'a.rb'], selection: :targets))

      expect(Umarell::Command).to have_received(:new).with('shellcheck', ['bin/greet'], chdir: './')
    end
  end

  context 'without a git repository' do
    it 'skips the tools that select files with git' do
      expect { run_cli(Umarell::Request.new) }.to output(
        /trufflehog: skipped \(not a git repository\).*shellcheck: skipped \(not a git repository\)/m
      ).to_stdout
    end

    it 'fails them when strict' do
      status = nil

      expect { status = run_cli(Umarell::Request.new(strict: true)) }
        .to output(/umarell: not a git repository\n.*trufflehog: failed/m).to_stdout
      expect(status).to eq(1)
    end
  end

  context 'with GitHub workflows' do
    it 'runs actionlint and zizmor on the workflow files' do
      write_files('.github/workflows/ci.yml' => '', '.github/workflows/release.yaml' => '', '.github/a.yml' => '')
      files = %w[.github/workflows/ci.yml .github/workflows/release.yaml]

      run_cli(Umarell::Request.new)

      expect(Umarell::Command).to have_received(:new).with('actionlint', files, chdir: './')
      expect(Umarell::Command).to have_received(:new).with('zizmor', ['--offline', *files], chdir: './')
    end

    it 'skips them when the project has no workflow' do
      expect { run_cli(Umarell::Request.new) }.to output(
        /actionlint: skipped \(no supported files\).*zizmor: skipped \(no supported files\)/m
      ).to_stdout
      expect(Umarell::Command).not_to have_received(:new).with('zizmor', any_args)
    end
  end

  context 'with a .umarell.yml that umarell cannot use' do
    it 'aborts on broken YAML' do
      write_files('.umarell.yml' => 'qlty: [')

      expect { Umarell::Request.for('./') }.to abort_with(/\.umarell\.yml/)
    end

    it 'aborts on an unknown key' do
      write_files('.umarell.yml' => "qlty:\n  limits:\n    smell: 1\n")

      expect { Umarell::Request.for('./') }.to abort_with(/unknown key.*smell/)
    end

    it 'aborts on a limit that is not a number' do
      write_files('.umarell.yml' => "qlty:\n  limits:\n    smells: many\n")

      expect { Umarell::Request.for('./') }.to abort_with(/smells is not a number/)
    end

    it 'aborts on a folder to link outside the project' do
      write_files('.umarell.yml' => "mutations:\n  link: [vendor/../../gems]\n")

      expect { Umarell::Request.for('./') }.to abort_with(/link is not a list of paths inside the project/)
    end

    it 'aborts on a file it cannot read' do
      FileUtils.mkdir('.umarell.yml')

      expect { Umarell::Request.for('./') }.to abort_with(/\.umarell\.yml/)
    end
  end

  context 'with limits on the whole tree' do
    let(:qlty) do
      { 'qlty' => ->(arguments, _) { success.with(stdout: fixture("qlty_#{arguments.first}.json")) } }
    end

    it 'fails qlty when the tree passes a limit' do
      write_files('.umarell.yml' => "qlty:\n  limits:\n    smells: 1\n")
      status = nil

      expect(document { status = run_cli(Umarell::Request.for('./', only: ['qlty'], format: :json), qlty) }).to include(
        'tools' => [{ 'name' => 'qlty', 'status' => 'failed', 'seconds' => 0.0 }],
        'offenses' => [{ 'tool' => 'qlty', 'file' => nil, 'line' => nil, 'rule' => 'smells',
                         'message' => 'Smells: 6, the limit is 1 (5 over)' }]
      )
      expect(status).to eq(1)
    end

    it 'annotates a finding that names no file' do
      write_files('.umarell.yml' => "qlty:\n  limits:\n    smells: 1\n")

      expect { run_cli(Umarell::Request.for('./', only: ['qlty'], format: :github), qlty) }
        .to output(/^::error title=smells::Smells: 6, the limit is 1 \(5 over\)$/).to_stdout
    end

    it 'passes qlty at the limit' do
      write_files('.umarell.yml' => <<~YAML)
        qlty:
          limits:
            smells: 6
            debt_minutes: 372
            complexity_per_1000_lines: 855.4
      YAML
      status = nil

      expect { status = run_cli(Umarell::Request.for('./', only: ['qlty'], verbose: true), qlty) }
        .to output(/Smells: 6, the limit is 6\n.*qlty: passed/m).to_stdout
      expect(status).to eq(0)
    end

    it 'skips qlty when .umarell.yml sets no limit' do
      write_files('.umarell.yml' => "mutations:\n  workers: 2\n")

      expect { run_cli(Umarell::Request.for('./', only: ['qlty'], strict: true)) }
        .to output(/qlty: skipped \(no limit set in \.umarell\.yml\)/).to_stdout
    end

    it 'skips qlty on a scoped run' do
      write_files('.umarell.yml' => "qlty:\n  limits:\n    smells: 1\n")

      expect { run_cli(Umarell::Request.for('./', only: ['qlty'], files: ['a.rb'], selection: :targets)) }
        .to output(/qlty: skipped \(runs only on the whole project\)/).to_stdout
    end
  end

  context 'with the smells a branch adds' do
    let(:request) { Umarell::Request.for('./', only: ['smells'], files: ['b.rb'], selection: :changed) }
    let(:none) { success.with(stdout: '[]') }
    let(:results) do
      { 'qlty' => ->(_, options) { options[:chdir] == '.' ? success.with(stdout: fixture('qlty_smells.json')) : none },
        'reek' => ->(_, options) { options[:chdir] == '.' ? success.with(stdout: fixture('reek.json')) : none } }
    end

    it 'lists the smells a scoped run added as advisory' do
      edit_a_committed_file
      status = nil

      expect { status = run_cli(request, results) }.to output(
        /^b\.rb:3: \(NilCheck\) A#m performs a nil-check$.*New code smells since main: \d+, advisory
.*: advisory in 0\.0s\n\z/m
      ).to_stdout
      expect(status).to eq(0)
    end

    it 'puts the new smells in the JSON document' do
      edit_a_committed_file

      expect(document { run_cli(request.with(format: :json), results) }).to include(
        'tools' => [{ 'name' => 'smells', 'status' => 'advisory', 'seconds' => 0.0 }],
        'offenses' => include({ 'tool' => 'smells', 'file' => 'b.rb', 'line' => 3, 'rule' => 'NilCheck',
                                'message' => 'A#m performs a nil-check' })
      )
    end

    it 'skips smells on a whole-project run' do
      expect { run_cli(request.with(files: [], selection: :project)) }
        .to output(/smells: skipped \(runs only on selected files\)/).to_stdout
    end

    it 'skips smells without a Qlty configuration, strict or not' do
      write_files('b.rb' => '')

      [true, false].each do |strict|
        expect { run_cli(request.with(strict:)) }.to output(%r{smells: skipped \(no \.qlty/qlty\.toml\)}).to_stdout
      end
    end

    it 'fails smells when Qlty exits with an error' do
      edit_a_committed_file
      status = nil

      expect { status = run_cli(request, 'qlty' => success.with(status: 99, stderr: "Failed to get entries\n")) }
        .to output(/Failed to get entries\n.*smells: failed/m).to_stdout
      expect(status).to eq(1)
    end

    def edit_a_committed_file
      init_repository
      write_files('.qlty/qlty.toml' => '', 'b.rb' => 'committed')
      commit_all
      write_files('b.rb' => 'edited')
    end
  end

  context 'with the coverage subcommand' do
    let(:tools) { Umarell::SUBCOMMANDS.fetch('coverage') }
    let(:uncovered) { success.with(status: 1, stdout: fixture('undercover.json')) }

    before do
      init_repository
      write_files('a.rb' => '', 'b.rb' => '', '.gitignore' => "coverage/\n", 'coverage/coverage.json' => '{}')
      commit_all
      write_files('a.rb' => 'changed')
    end

    it 'fails when a changed line has no covering spec' do
      status = nil

      expect(document { status = run_cli(Umarell::Request.new(format: :json), { 'undercover' => uncovered }, tools) })
        .to include('offenses' => include(a_hash_including('file' => 'lib/tally.rb', 'line' => 17,
                                                           'rule' => 'uncovered')))
      expect(status).to eq(1)
    end

    it 'annotates a changed line that has no covering spec' do
      status = nil

      expect { status = run_cli(Umarell::Request.new(format: :github), { 'undercover' => uncovered }, tools) }
        .to output(%r{^::error file=lib/tally\.rb,line=17,title=uncovered::}).to_stdout
      expect(status).to eq(1)
    end

    it 'lists a changed file no spec loaded, at the line each class and method starts' do
      unloaded = success.with(status: 1, stdout: fixture('undercover_unloaded.json'))

      offenses = document { run_cli(Umarell::Request.new(format: :json), { 'undercover' => unloaded }, tools) }
                 .fetch('offenses')

      expect(offenses.map { |offense| offense.values_at('file', 'line') }).to contain_exactly(
        ['lib/fresh.rb', 1], ['lib/fresh.rb', 2], ['lib/tally.rb', 5]
      )
    end

    it 'passes when every changed line is covered' do
      status = nil

      expect { status = run_cli(Umarell::Request.new, {}, tools) }.to output(/coverage: passed in 0\.0s\n\z/).to_stdout
      expect(status).to eq(0)
      expect(Umarell::Command).to have_received(:new).with(
        'undercover', ['--compare', `git rev-parse main`.chomp, '--simplecov', 'coverage/coverage.json', '--no-hint']
      )
    end

    it 'checks every change since the base when the subcommand gets no path' do
      stub_const('ARGV', ['coverage'])
      allow(Umarell::Command).to receive(:new) { command_returning(success) }

      expect { described_class.start }.to output(/coverage: passed in 0\.0s\n\z/).to_stdout
      expect(Umarell::Command).to have_received(:new).with('undercover', start_with('--compare'))
    end

    it 'fails with a message when there is no SimpleCov report' do
      FileUtils.rm('coverage/coverage.json')
      status = nil

      expect { status = run_cli(Umarell::Request.new, {}, tools) }
        .to output(%r{umarell: no coverage/coverage\.json: .*coverage: failed}m).to_stdout
      expect(status).to eq(1)
      expect(Umarell::Command).not_to have_received(:new)
    end

    it 'narrows the check to the given paths' do
      run_cli(Umarell::Request.new(files: %w[a.rb b.rb], selection: :targets), {}, tools)

      expect(Umarell::Command).to have_received(:new).with('undercover', include('--include-files', 'a.rb,b.rb'))
    end

    it 'prints the JSON document for coverage' do
      covered = success.with(stdout: '{"warnings":[]}')

      expect(document { run_cli(Umarell::Request.new(format: :json), { 'undercover' => covered }, tools) }).to eq(
        'version' => Umarell::VERSION,
        'tools' => [{ 'name' => 'coverage', 'status' => 'passed', 'seconds' => 0.0 }],
        'offenses' => []
      )
    end

    it 'skips the check when nothing changed' do
      write_files('a.rb' => '')

      expect { run_cli(Umarell::Request.new, {}, tools) }
        .to output(/coverage: skipped \(no changed files\)/).to_stdout
    end
  end

  context 'with the mutations subcommand' do
    let(:tools) { Umarell::SUBCOMMANDS.fetch('mutations') }
    # Fails, the way specs that notice a mutant do, when the sandbox copy differs from the checkout
    let(:noticing) do
      lambda do |_arguments, options|
        copy = File.join(options.fetch(:chdir), 'lib/tally.rb')
        File.read(copy) == File.read('lib/tally.rb') ? success : success.with(status: 1)
      end
    end

    before do
      init_repository
      write_files('.gitignore' => "/tmp\n", 'lib/tally.rb' => "class Tally\n  def up\n    1\n  end\nend\n",
                  'spec/tally_spec.rb' => '', 'spec/spec_helper.rb' => '')
      commit_all
      write_files('lib/tally.rb' => "class Tally\n  def up\n    2\n  end\nend\n")
    end

    it 'lists a surviving mutant and exits 0' do
      status = nil

      expect { status = run_cli(Umarell::Request.new, {}, tools) }.to output(
        %r{Specs: spec/tally_spec.rb\nSpec selection: every spec for every mutant, no usable recorded coverage run
lib/tally.rb:3 revert 1-line hunk: SURVIVED\nMutants: 1, survived: 1, unproven: 0, advisory.*mutations: advisory}m
      ).to_stdout
      expect(status).to eq(0)
    end

    it 'puts each surviving mutant in the JSON document' do
      expect(document { run_cli(Umarell::Request.new(format: :json), {}, tools) }).to include(
        'tools' => [{ 'name' => 'mutations', 'status' => 'advisory', 'seconds' => 0.0 }],
        'offenses' => [{ 'tool' => 'mutations', 'file' => 'lib/tally.rb', 'line' => 3, 'rule' => 'survived',
                         'message' => 'revert 1-line hunk' }]
      )
    end

    it 'passes when every mutant is killed' do
      expect { run_cli(Umarell::Request.new(verbose: true), { 'bundle' => noticing }, tools) }
        .to output(/hunk: killed\nMutants: 1, survived: 0, unproven: 0, advisory\n\n.*mutations: passed/m).to_stdout
    end

    it 'prints only its summary line when every mutant is killed' do
      expect { run_cli(Umarell::Request.new, { 'bundle' => noticing }, tools) }
        .to output(/\A(?!.*hunk: killed).*mutations: passed in 0\.0s\n\z/m).to_stdout
    end

    it 'counts the changes that only delete lines, which it does not check' do
      write_files('lib/tally.rb' => "class Tally\n  def up\n    1\n  end\n\n  def down\n    2\n  end\n\n  A = 1\nend\n")
      commit_all
      write_files('lib/tally.rb' => "class Tally\n  def up\n  end\n\n  def down\n    3\n  end\n\nend\n",
                  'lib/added.rb' => "ADDED = 1\n")

      expect { run_cli(Umarell::Request.new, {}, tools) }.to output(
        /Mutants: 1, survived: 1, unproven: 0, advisory\nChanges that only delete lines, not checked: 2\n/
      ).to_stdout
    end

    it 'says why it has no mutant when every change only deletes lines' do
      write_files('lib/tally.rb' => "class Tally\n  def up\n  end\nend\n")

      expect { run_cli(Umarell::Request.new(verbose: true), {}, tools) }.to output(
        /Mutants: 0, .*\nChanges that only delete lines, not checked: 1\n.*mutations: passed/m
      ).to_stdout
    end

    it 'skips with no changed source file' do
      commit_all

      expect { run_cli(Umarell::Request.new, {}, tools) }
        .to output(/mutations: skipped \(no changed source files\)/).to_stdout
    end

    it 'skips with no spec among the given paths' do
      expect { run_cli(Umarell::Request.new(files: ['lib/tally.rb'], selection: :targets), {}, tools) }
        .to output(/mutations: skipped \(no specs to run the mutants against\)/).to_stdout
    end

    it 'mutates only the given files under the source folders' do
      write_files('spec/spec_helper.rb' => "HELP = 1\n")
      files = %w[lib/tally.rb spec/spec_helper.rb spec/tally_spec.rb]

      expect { run_cli(Umarell::Request.new(files:, selection: :targets), {}, tools) }
        .to output(%r{no usable recorded coverage run\nlib/tally.rb:3 [^\n]*\nMutants: 1,}).to_stdout
    end

    it 'fails when the specs fail before any mutation' do
      status = nil

      expect { status = run_cli(Umarell::Request.new, { 'bundle' => success.with(status: 1) }, tools) }
        .to output(/umarell: the specs fail before any mutation.*mutations: failed/m).to_stdout
      expect(status).to eq(1)
    end

    it 'runs the command and workers .umarell.yml names' do
      write_files('.umarell.yml' => "mutations:\n  command: bin/rspec --no-color\n  workers: 2\n")

      run_cli(Umarell::Request.for('./'), {}, tools)

      expect(Umarell::Command).to have_received(:new).twice.with(
        'bin/rspec', %w[--no-color --fail-fast --order defined spec/tally_spec.rb],
        environment: include('COVERAGE' => nil), chdir: end_with('/tmp/mutants/1').or(end_with('/tmp/mutants/2'))
      )
      expect(Dir.children('tmp/mutants')).to contain_exactly('1', '2')
    end
  end

  context 'with a project folder on disk' do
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
      FileUtils.rm('.rubocop.yml')

      run_cli(Umarell::Request.new)

      expect(Umarell::Command).to have_received(:new)
        .with('rubocop', anything, environment: { 'XDG_CONFIG_HOME' => end_with('/config/ruby') })
    end

    it 'adds the Rails plugins for a Rails application' do
      FileUtils.rm('.rubocop.yml')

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

  # What the block prints on standard output, parsed
  def document
    output = StringIO.new
    allow($stdout).to receive(:write) { |*strings| output.write(*strings) }
    yield
    JSON.parse(output.string)
  end

  def fixture(name)
    File.read(File.expand_path("../fixtures/#{name}", __dir__))
  end

  # Runs the CLI with every command replaced by a double; results maps a command name to what it returns, or to
  # a callable that gets the command's arguments and options
  it 'stops on ctrl-c with the status a shell gives an interrupted command' do
    status = nil

    expect { status = run_cli(Umarell::Request.new(only: ['reek']), { 'reek' => ->(*) { raise Interrupt } }) }
      .to output("\numarell: interrupted\n").to_stderr.and output("~~~~~~~ [Umarell] Running reek\n\n").to_stdout
    expect(status).to eq(130)
  end

  def run_cli(request, results = {}, tools = Umarell::TOOLS)
    allow(Umarell::Command).to receive(:new) do |name, *arguments, **options|
      command_returning(results.fetch(name, success), *arguments, options)
    end
    described_class.new(tools, instance_double(Umarell::Arguments, parse: request)).run
  end

  def command_returning(result, *call)
    command = instance_double(Umarell::Command)
    allow(command).to receive(:run) { result.is_a?(Proc) ? result.call(*call) : result }
    command
  end
end
