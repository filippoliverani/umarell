# frozen_string_literal: true

require 'date'
require 'json'
require 'timeout'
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
      ENV.update('HOME' => dir, 'XDG_CONFIG_HOME' => dir, 'XDG_CACHE_HOME' => File.join(dir, 'caches'))
      FileUtils.touch([File.join(dir, '.rubocop.yml'), File.join(dir, '.reek.yml')])
      # Keeps Herb's root here when the folder that holds temporary files has a README.md
      FileUtils.mkdir(File.join(dir, '.herb'))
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
      ['brakeman', %w[-q --no-pager --no-summary -o /dev/stdout -w2 an_app]],
      ['rubocop', %w[--force-exclusion --only-recognized-file-types an_app]],
      ['erb_lint', ['--allow-no-files', 'an_app']],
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

  it "gives erb_lint the selected files the project's glob names" do
    write_files('.erb_lint.yml' => %(glob: "**/*.{html,text}{+*,}.erb"\n))

    run_cli(Umarell::Request.new(files: %w[app/views/a.text.erb app/views/a.html.erb ./index.html.erb README.md]))

    expect(Umarell::Command).to have_received(:new)
      .with('erb_lint', %w[--allow-no-files app/views/a.text.erb app/views/a.html.erb ./index.html.erb])
  end

  it 'matches the selected templates with a glob that starts with ./' do
    write_files('.erb_lint.yml' => %(glob: "./app/views/**/*.erb"\n))

    run_cli(Umarell::Request.new(files: %w[app/views/a.html.erb lib/b.html.erb]))

    expect(Umarell::Command).to have_received(:new).with('erb_lint', %w[--allow-no-files app/views/a.html.erb])
  end

  it "keeps erb_lint's default glob when .erb_lint.yml does not parse" do
    write_files('.erb_lint.yml' => "glob: [\n")

    run_cli(Umarell::Request.new(files: %w[app/views/a.text.erb app/views/a.html.erb]))

    expect(Umarell::Command).to have_received(:new).with('erb_lint', %w[--allow-no-files app/views/a.html.erb])
  end

  it 'keeps a file name that starts with a dash from being read as an option' do
    run_cli(Umarell::Request.new(files: ['-r./a.rb']))

    expect(Umarell::Command).to have_received(:new).with('reek', ['--force-exclusion', './-r./a.rb'])
  end

  it 'runs brakeman and skips bundler-audit when the lockfile is not selected' do
    request = Umarell::Request.new(rails: true, files: ['app/a.rb', 'app/views/a.html.erb', 'README.md'])

    expect { run_cli(request) }
      .to output(/^bundler-audit +skipped  Gemfile\.lock is not among the selected files$/).to_stdout
    expect(Umarell::Command).not_to have_received(:new).with('bundler-audit', anything)
    expect(Umarell::Command).to have_received(:new)
      .with('brakeman', %w[-q --no-pager --no-summary -o /dev/stdout -w2 -f json ./])
  end

  it 'skips a tool when no selected file is supported' do
    status = nil

    expect { status = run_cli(Umarell::Request.new(files: ['README.md'])) }
      .to output(/^erb_lint +skipped  no supported files$/).to_stdout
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
      .to output(/^brakeman +skipped  not a Rails application: no app folder$/).to_stdout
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
      bundler-audit  skipped  Gemfile.lock is not among the selected files
      brakeman       skipped  not a Rails application: no app folder
      rubocop        failed   0.0s
      erb_lint       skipped  no supported files
      reek           passed   0.0s
      trufflehog     passed   0.0s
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
      escapes        skipped  no supported files
      npm-lockfile   skipped  no package-lock.json
      specs          skipped  no supported files
      ==> 1 failed, 2 passed, 17 skipped in 0.0s
    SUMMARY

    expect { run_cli(Umarell::Request.new(files: ['README.md']), 'rubocop' => success.with(status: 1)) }
      .to output(end_with(summary)).to_stdout
  end

  it 'prints nothing for a tool that passed' do
    tools = [Umarell::Tool.new(name: 'a_command'), Umarell::Tool.new(name: 'another_command')]

    expect { run_cli(Umarell::Request.new, { 'a_command' => success.with(stdout: "a.rb:1\n") }, tools) }
      .to output(<<~OUTPUT).to_stdout
        ==> Running 2 tools

        a_command        passed  0.0s
        another_command  passed  0.0s
        ==> 2 passed in 0.0s
      OUTPUT
  end

  it "prints a passing tool's output under its line with --verbose" do
    tools = [Umarell::Tool.new(name: 'a_command'), Umarell::Tool.new(name: 'another_command')]

    expect { run_cli(Umarell::Request.new(verbose: true), { 'a_command' => success.with(stdout: "a.rb:1\n") }, tools) }
      .to output(<<~OUTPUT).to_stdout
        ==> Running 2 tools

        ==> a_command: passed in 0.0s
        a.rb:1

        a_command        passed  0.0s
        another_command  passed  0.0s
        ==> 2 passed in 0.0s
      OUTPUT
  end

  it 'shows the seconds each tool and the whole run took' do
    tools = [Umarell::Tool.new(name: 'a_command'), Umarell::Tool.new(name: 'another_command')]
    results = { 'a_command' => success.with(status: 1, stdout: "a.rb:1\n") }
    allow(Umarell::Clock).to receive(:now).and_return(0.0, 1.0, 2.5, 3.0, 3.5, 4.5)

    expect { run_cli(Umarell::Request.new(autofix: true), results, tools) }.to output(end_with(<<~SUMMARY)).to_stdout
      a_command        failed  1.5s
      another_command  passed  0.5s
      ==> 1 failed, 1 passed in 4.5s
    SUMMARY
  end

  it 'says why a tool failed when it printed nothing' do
    tools = [Umarell::Tool.new(name: 'a_command')]

    expect { run_cli(Umarell::Request.new, { 'a_command' => success.with(status: 3) }, tools) }
      .to output(<<~OUTPUT).to_stdout
        ==> Running a_command

        ==> a_command: failed in 0.0s
        exited with status 3 and printed nothing

        a_command  failed  0.0s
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

  it 'stops on ctrl-c with the status a shell gives an interrupted command' do
    status = nil

    expect { status = run_cli(Umarell::Request.new(only: ['reek']), { 'reek' => ->(*) { raise Interrupt } }) }
      .to output("\numarell: interrupted\n").to_stderr.and output("==> Running reek\n\n").to_stdout
    expect(status).to eq(130)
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
        .to output(/^a\.rb:1 smells\n.*^an_advisory  advisory  0\.0s\n\z/m).to_stdout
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
        .to output(/\A.*Running reek\n\n.*^reek  passed  0\.0s\n\z/).to_stdout
      expect(Umarell::Command).to have_received(:new).with('reek', anything)
      expect(Umarell::Command).not_to have_received(:new).with('rubocop', anything)
    end

    it 'leaves out the tools --except names' do
      expect { run_cli(Umarell::Request.new(except: ['reek'])) }
        .to output(/\A(?!.*reek).*^rubocop +passed/m).to_stdout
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

    it 'runs bundler-audit when the lockfile is modified' do
      run_cli(Umarell::Request.new(files: ['Gemfile.lock'], selection: :modified))

      expect(Umarell::Command).to have_received(:new).with('bundler-audit', %w[check --update ./])
    end

    it 'runs bundler-audit when the lockfile is among the targets' do
      run_cli(Umarell::Request.new(files: ['./Gemfile.lock', 'a.rb'], selection: :targets))

      expect(Umarell::Command).to have_received(:new).with('bundler-audit', %w[check --update ./])
    end

    it 'skips npm-audit in a project without package-lock.json' do
      expect { run_cli(Umarell::Request.new) }.to output(/^npm-audit +skipped  no package-lock\.json$/).to_stdout
      expect(Umarell::Command).not_to have_received(:new).with('npm', any_args)
    end

    it 'runs npm-audit when package-lock.json is among the targets' do
      write_files('package-lock.json' => '{}')

      run_cli(Umarell::Request.new(files: ['./package-lock.json', 'a.rb'], selection: :targets))

      expect(Umarell::Command).to have_received(:new).with('npm', %w[audit --omit=dev], chdir: './')
    end

    it 'skips npm-audit when package-lock.json is not selected' do
      write_files('package-lock.json' => '{}')

      expect { run_cli(Umarell::Request.new(files: ['a.rb'], selection: :targets)) }
        .to output(/^npm-audit +skipped  package-lock\.json is not among the selected files$/).to_stdout
      expect(Umarell::Command).not_to have_received(:new).with('npm', any_args)
    end

    it "lists npm-audit's advisories" do
      write_files('package-lock.json' => '{}')
      found = success.with(status: 1, stdout: fixture('npm_audit.json'))
      status = nil

      expect(document { status = run_cli(Umarell::Request.new(only: ['npm-audit'], format: :json), 'npm' => found) })
        .to include('offenses' => include(
          { 'tool' => 'npm-audit', 'file' => 'package-lock.json', 'line' => nil, 'rule' => 'GHSA-xvch-5gv4-984h',
            'message' => 'minimist >=1.0.0 <1.2.6: Prototype Pollution in minimist' }
        ))
      expect(status).to eq(1)
    end

    it "leaves out the advisories the project's audit-level accepts" do
      write_files('package-lock.json' => '{}')
      accepted = success.with(stdout: fixture('npm_audit.json'))

      expect(document { run_cli(Umarell::Request.new(only: ['npm-audit'], format: :json), 'npm' => accepted) })
        .to include('tools' => [include('name' => 'npm-audit', 'status' => 'passed')], 'offenses' => [])
    end

    it 'says so and runs no tool when nothing changed' do
      expect { run_cli(Umarell::Request.new(selection: :changed)) }.to output("umarell: no changed files\n").to_stdout
      expect(Umarell::Command).not_to have_received(:new)
    end

    it 'runs the tools when a change only deletes files' do
      deletion = Umarell::Request.new(selection: :changed, deleted: ['a.rb'])
      status = nil

      expect { status = run_cli(deletion) }.to output(
        match(/^brakeman +skipped  not a Rails application: no app folder$/)
          .and(match(/^rubocop +skipped  no supported files$/)).and(match(/\A(?!.*no changed files)/m))
      ).to_stdout
      expect(status).to eq(0)
      tools = document { run_cli(deletion.with(format: :json)) }.fetch('tools')
      expect(tools.map { |tool| tool.fetch('status') }.uniq).to eq(['skipped'])
      expect(tools.map { |tool| tool.fetch('name') }).to include('brakeman', 'qlty')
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

  context 'with brakeman on a selection of files' do
    let(:scan) { { 'brakeman' => success.with(status: 3, stdout: fixture('brakeman_rendered.json')) } }

    it 'lists the brakeman warnings the selected files take part in' do
      request = Umarell::Request.new(rails: true, only: ['brakeman'], selection: :modified,
                                     files: ['app/controllers/users_controller.rb'], format: :json)
      status = nil

      expect(document { status = run_cli(request, scan) }.fetch('offenses')).to eq(
        [{ 'tool' => 'brakeman', 'file' => 'app/views/users/show.html.erb', 'line' => 1,
           'rule' => 'CrossSiteScripting', 'message' => 'Unescaped parameter value' },
         { 'tool' => 'brakeman', 'file' => 'app/controllers/users_controller.rb', 'line' => 8,
           'rule' => 'SQL', 'message' => 'Possible SQL injection' }]
      )
      expect(status).to eq(1)
    end

    it 'prints one line per brakeman warning in a text run' do
      request = Umarell::Request.new(rails: true, only: ['brakeman'], selection: :modified,
                                     files: ['app/controllers/users_controller.rb'])

      expect { run_cli(request, scan) }.to output(include(<<~OUTPUT)).to_stdout
        ==> brakeman: failed in 0.0s
        app/views/users/show.html.erb:1: (CrossSiteScripting) Unescaped parameter value
        app/controllers/users_controller.rb:8: (SQL) Possible SQL injection
      OUTPUT
      expect(Umarell::Command).to have_received(:new)
        .with('brakeman', %w[-q --no-pager --no-summary -o /dev/stdout -w2 -f json ./])
    end

    it 'passes brakeman when its warnings are in other files' do
      request = Umarell::Request.new(rails: true, only: ['brakeman'], selection: :modified, files: ['README.md'])
      status = nil

      expect { status = run_cli(request, scan) }.to output(/^brakeman +passed/).to_stdout
      expect(status).to eq(0)
    end

    it 'keeps failing on what brakeman could not read' do
      request = Umarell::Request.new(rails: true, only: ['brakeman'], selection: :modified, files: ['README.md'])
      report = '{"warnings":[],"errors":[{"error":"app/models/broken.rb:3 :: parse error","location":"x"}]}'
      status = nil

      expect { status = run_cli(request, 'brakeman' => success.with(status: 7, stdout: report)) }
        .to output(%r{^app/models/broken\.rb:3 :: parse error$}).to_stdout
      expect(status).to eq(1)
    end
  end

  context 'with brakeman on what a change causes in other files' do
    let(:request) do
      Umarell::Request.new(rails: true, only: ['brakeman'], selection: :changed, format: :json,
                           files: ['app/controllers/application_controller.rb'])
    end
    let(:in_the_view) { warning_in('app/views/users/show.html.erb') }
    let(:in_the_model) { warning_in('app/models/user.rb') }
    let(:view_offense) do
      { 'tool' => 'brakeman', 'file' => 'app/views/users/show.html.erb', 'line' => 1,
        'rule' => 'CrossSiteScripting', 'message' => 'Unescaped parameter value' }
    end

    before do
      init_repository
      commit_all
    end

    it 'lists a warning in another file that the base does not have' do
      scans = scans(working: [in_the_model, in_the_view], base: [in_the_model])

      expect(status_and_offenses(request, scans)).to eq([1, [view_offense]])
    end

    it 'does not take a warning whose line moved for a new one' do
      scans = scans(working: [in_the_model.merge('line' => 9)], base: [in_the_model])

      expect(status_and_offenses(request, scans)).to eq([0, []])
    end

    it 'lists the second of two warnings that read the same when the base has one' do
      scans = scans(working: [in_the_model, in_the_model.merge('line' => 30)], base: [in_the_model])

      expect(status_and_offenses(request, scans)).to match([1, [a_hash_including('line' => 30)]])
    end

    it 'scans the base with the ignore file the base has' do
      write_files('config/brakeman.ignore' => '{"ignored_warnings":[{"fingerprint":"f53d"}]}')
      commit_all
      write_files('config/brakeman.ignore' => '{"ignored_warnings":[]}')
      ignored = nil
      scan = lambda do |arguments, _options|
        next report_of([in_the_model]) if arguments.last == './'

        ignored = File.read(File.join(arguments.last, 'config/brakeman.ignore'))
        report_of([])
      end

      expect(status_and_offenses(request, 'brakeman' => scan, 'git' => real_git))
        .to match([1, [a_hash_including('file' => 'app/models/user.rb')]])
      expect(ignored).to eq('{"ignored_warnings":[{"fingerprint":"f53d"}]}')
    end

    it 'does not take a warning on a lockfile git ignores for a new one' do
      write_files('.gitignore' => "Gemfile.lock\n")
      commit_all
      write_files('Gemfile.lock' => 'rails 4')

      expect(status_and_offenses(request, lockfile_scans)).to eq([0, []])
    end

    it 'lists a warning on a lockfile the change adds' do
      write_files('Gemfile.lock' => 'rails 4')

      expect(status_and_offenses(request, lockfile_scans)).to match([1, [a_hash_including('file' => 'Gemfile.lock')]])
    end

    it 'scans the base with its own lockfile when the change makes git ignore it' do
      write_files('Gemfile.lock' => 'rails 8')
      commit_all
      git('rm', '--quiet', '--cached', 'Gemfile.lock')
      write_files('.gitignore' => "Gemfile.lock\n", 'Gemfile.lock' => 'rails 4')

      expect(status_and_offenses(request, lockfile_scans)).to match([1, [a_hash_including('file' => 'Gemfile.lock')]])
    end

    it 'looks for what a deleted file caused' do
      deletion = request.with(files: [], deleted: ['config/application.rb'], selection: :modified)

      expect(status_and_offenses(deletion, scans(working: [in_the_view], base: []))).to eq([1, [view_offense]])
    end

    it 'scans the base only when a warning is in another file' do
      selected = warning_in('app/controllers/application_controller.rb')

      run_cli(request, scans(working: [selected], base: []))

      expect(Umarell::Command).to have_received(:new).with('brakeman', anything).once
    end

    it 'takes every warning for new when the base holds no application' do
      no_application = success.with(status: 4, stderr: "Please supply the path to a Rails application\n")

      expect(status_and_offenses(request, scans(working: [in_the_view], base_scan: no_application)))
        .to eq([1, [view_offense]])
    end

    it 'fails when the scan of the base prints no report' do
      broken = success.with(status: 1, stderr: "brakeman crashed\n")
      status = nil

      expect { status = run_cli(request.with(format: :text), scans(working: [in_the_view], base_scan: broken)) }
        .to output(/brakeman crashed\n.*^brakeman +failed/m).to_stdout
      expect(status).to eq(1)
    end

    it 'keeps the selected files warnings and passes without a base' do
      git('branch', '-m', 'work')
      scans = scans(working: [in_the_view], base: [])

      expect(status_and_offenses(request, scans)).to eq([0, []])
      expect { run_cli(request.with(format: :text, verbose: true), scans) }.to output(
        include('umarell: brakeman warnings in other files not compared, no base to compare with: ' \
                "git knows none of origin/HEAD, origin/main, main: 1\n")
      ).to_stdout
    end

    it 'fails without a base under --strict' do
      git('branch', '-m', 'work')

      expect(run_cli(request.with(strict: true), scans(working: [in_the_view], base: []))).to eq(1)
    end

    it 'gives the scan of the base the confidence level the base asks for' do
      write_files('config/brakeman.yml' => ":min_confidence: 0\n")
      commit_all
      FileUtils.rm('config/brakeman.yml')

      run_cli(request, { **scans(working: [in_the_model]), 'git' => real_git })

      expect(Umarell::Command).to have_received(:new)
        .with('brakeman', %w[-q --no-pager --no-summary -o /dev/stdout -w2 -f json ./])
      expect(Umarell::Command).to have_received(:new)
        .with('brakeman', ['-q', '--no-pager', '--no-summary', '-o', '/dev/stdout', '-q', '-f', 'json',
                           a_string_including('umarell-base')])
    end

    it 'does not scan an unchanged base again, and finds the same' do
      expect(base_scans).to eq([1, [1, [view_offense]]])
      expect(base_scans).to eq([0, [1, [view_offense]]])
    end

    it 'scans a new base' do
      expect(base_scans).to match([1, anything])
      write_files('app/models/user.rb' => '')
      commit_all

      expect(base_scans).to match([1, anything])
    end

    it 'scans the base again with another version of brakeman' do
      expect(base_scans(version: '8.1.1')).to match([1, anything])
      expect(base_scans(version: '8.1.2')).to match([1, anything])
    end

    it 'scans the base again when the lockfile git ignores changes' do
      write_files('.gitignore' => "Gemfile.lock\n", 'Gemfile.lock' => 'rails 7')
      commit_all

      expect(base_scans).to match([1, anything])
      write_files('Gemfile.lock' => 'rails 8')
      expect(base_scans).to match([1, anything])
    end

    it 'scans the base again when the brakeman configuration of the home folder changes' do
      require 'brakeman'
      stub_const('Brakeman::CONFIG_FILES', [File.expand_path('home.yml')])

      expect(base_scans).to match([1, anything])
      write_files('home.yml' => ":skip_files:\n  - app/models/\n")
      expect(base_scans).to match([1, anything])
    end

    it 'scans the base again the next day, when a version can have reached its end of life, and drops the old report' do
      base_scans
      report = Dir['caches/umarell/brakeman/*'].first
      File.utime(Time.now - 90_000, Time.now - 90_000, report)
      allow(Date).to receive(:today).and_return(Date.today + 1)

      expect(base_scans).to match([1, anything])
      expect(Dir['caches/umarell/brakeman/*']).to contain_exactly(satisfy { |path| path != report })
    end

    it 'scans the base again after a scan that could not read every file' do
      errors = [{ 'error' => 'Parsing app/a.rb took too long' }]

      expect(base_scans(errors:)).to match([1, anything])
      expect(base_scans).to match([1, anything])
    end

    it 'scans the base each time when its configuration names an ignore file, which brakeman reads outside the base' do
      write_files('config/brakeman.yml' => ":ignore_file: config/ours.ignore\n")
      commit_all

      expect(base_scans).to match([1, anything])
      expect(base_scans).to match([1, anything])
    end

    it 'scans the base again when the saved report is damaged' do
      base_scans
      File.write(Dir['caches/umarell/brakeman/*'].first, '{"warnings":')

      expect(base_scans).to eq([1, [1, [view_offense]]])
      expect(base_scans).to eq([0, [1, [view_offense]]])
    end

    it 'keeps the saved report from other users' do
      base_scans

      expect(Dir['caches/umarell/brakeman/*'].map { |path| File.stat(path).mode & 0o777 }).to eq([0o600])
    end

    it 'compares with the base when the cache folder cannot be written' do
      write_files('caches' => '')

      expect(base_scans).to eq([1, [1, [view_offense]]])
    end

    # How many times a run scans the base, and what the run finds
    def base_scans(**report)
      scanned = []
      found = status_and_offenses(request, 'brakeman' => scan_noting(scanned, **report), 'git' => real_git)
      [scanned.count { |folder| folder != './' }, found]
    end

    # A scan that adds its folder to the list, and warns about the view in the working tree only
    def scan_noting(scanned, version: '8.1.1', errors: [])
      lambda do |arguments, _options|
        scanned << arguments.last
        next report_of([in_the_view], version:) if scanned.last == './'

        report_of([], version:, errors:)
      end
    end

    def status_and_offenses(request, results)
      status = nil
      offenses = document { status = run_cli(request, results) }.fetch('offenses')
      [status, offenses]
    end

    def warning_in(file)
      JSON.parse(fixture('brakeman_rendered.json')).fetch('warnings').find { |warning| warning.fetch('file') == file }
    end

    def scans(working:, base: [], base_scan: report_of(base))
      { 'brakeman' => ->(arguments, _options) { arguments.last == './' ? report_of(working) : base_scan } }
    end

    # Scans that warn about the lockfile of the folder they are given when it holds rails 4
    def lockfile_scans
      { 'brakeman' => ->(arguments, _options) { report_of(lockfile_warnings(arguments.last)) }, 'git' => real_git }
    end

    def lockfile_warnings(folder)
      lockfile = File.join(folder, 'Gemfile.lock')
      return [] unless File.file?(lockfile) && File.read(lockfile) == 'rails 4'

      [in_the_model.merge('file' => 'Gemfile.lock')]
    end

    def report_of(warnings, errors: [], version: '8.1.1')
      report = { 'scan_info' => { 'brakeman_version' => version, 'ruby_version' => '4.1.0' }, 'warnings' => warnings,
                 'errors' => errors }
      success.with(status: warnings.empty? ? 0 : 3, stdout: JSON.generate(report))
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
          { 'name' => 'biome', 'status' => 'skipped' },
          { 'name' => 'herb-lint', 'status' => 'skipped' },
          { 'name' => 'npm-audit', 'status' => 'skipped' },
          { 'name' => 'smells', 'status' => 'skipped' },
          { 'name' => 'qlty', 'status' => 'skipped' },
          { 'name' => 'jscpd', 'status' => 'skipped' },
          { 'name' => 'cassettes', 'status' => 'skipped' },
          { 'name' => 'escapes', 'status' => 'skipped' },
          { 'name' => 'npm-lockfile', 'status' => 'skipped' },
          { 'name' => 'specs', 'status' => 'skipped' }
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
        include("==> rubocop: failed in 0.0s\n" \
                '::error file=a.rb,line=1,title=Style/FrozenStringLiteralComment::' \
                "Missing frozen string literal comment.\n" \
                "::error file=a.rb,line=1,title=Style/Sample::Use `sample` instead of `shuffle.first`.\n",
                "==> reek: failed in 0.0s\n",
                "\n::error file=b.rb,line=3,title=NilCheck::A#m performs a nil-check\n")
          .and(end_with("==> 2 failed, 3 passed, 15 skipped in 0.0s\n"))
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

  context 'with compact output' do
    let(:request) { Umarell::Request.new(rails: true, format: :compact) }

    it 'prints one line per offense under its tool, then the summary' do
      results = { 'rubocop' => success.with(status: 1, stdout: fixture('rubocop.json')),
                  'reek' => success.with(status: 2, stdout: fixture('reek.json')) }
      status = nil

      expect { status = run_cli(request, results) }.to output(
        include("==> rubocop: failed in 0.0s\n" \
                "a.rb:1: (Style/FrozenStringLiteralComment) Missing frozen string literal comment.\n" \
                "a.rb:1: (Style/Sample) Use `sample` instead of `shuffle.first`.\n",
                "==> reek: failed in 0.0s\n",
                "\nb.rb:3: (NilCheck) A#m performs a nil-check\n")
          .and(end_with("==> 2 failed, 3 passed, 15 skipped in 0.0s\n"))
      ).to_stdout
      expect(status).to eq(1)
    end

    it 'lists the findings of an advisory tool' do
      tools = advisory_with(file: 'a.rb', line: nil, rule: 'a-rule', message: 'look')
      status = nil

      expect { status = run_cli(request, {}, tools) }
        .to output(/^==> an_advisory: advisory in 0\.0s\na\.rb: \(a-rule\) look$/).to_stdout
      expect(status).to eq(0)
    end

    it 'prints a finding on one line when its message has several' do
      tools = advisory_with(file: 'a.rb', line: 2, rule: 'Lint/Syntax', message: "bad token\n(Ruby 2.7)")

      expect { run_cli(request, {}, tools) }
        .to output(%r{^a\.rb:2: \(Lint/Syntax\) bad token \(Ruby 2\.7\)$}).to_stdout
    end

    it 'starts the line of a finding without a file with its rule' do
      expect { run_cli(request, {}, advisory_with(file: nil, line: nil, rule: 'smells', message: 'Smells: 6')) }
        .to output(/^\(smells\) Smells: 6$/).to_stdout
    end

    it 'prints what a failed tool printed when it has no offense to list' do
      results = { 'reek' => success.with(status: 127, stderr: "umarell: reek: command not found\n") }

      expect { run_cli(request, results) }
        .to output(/reek: failed in 0\.0s\numarell: reek: command not found\n/).to_stdout
    end

    # An advisory tool with one offense
    def advisory_with(**offense)
      result = success.with(offenses: [Umarell::Offense.new(tool: 'an_advisory', **offense)])
      [Umarell::Tool.new(name: 'an_advisory', advisory: true, analysis: ->(*) { [result] })]
    end
  end

  context 'with an external tool that is not installed' do
    before { allow(Umarell::Command).to receive(:installed?) { |name| name != 'shellcheck' } }

    let(:selection) { { files: ['a_script'], selection: :targets, only: ['shellcheck'] } }

    it 'skips it and links its install page' do
      write_files('a_script' => "#!/bin/sh\n")
      status = nil

      expect { status = run_cli(Umarell::Request.new(**selection)) }.to output(
        /^shellcheck  skipped  shellcheck is not installed: #{Regexp.escape('https://github.com/koalaman/shellcheck#installing')}$/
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

    it 'skips it when strict and .umarell.yml says it is optional' do
      write_files('a_script' => "#!/bin/sh\n", '.umarell.yml' => "shellcheck:\n  optional: true\n")
      status = nil

      expect { status = run_cli(Umarell::Request.for('./', **selection, strict: true)) }
        .to output(/^shellcheck  skipped  shellcheck is not installed: /).to_stdout
      expect(status).to eq(0)
    end

    it 'skips it when it has nothing to check, even when strict' do
      write_files('a.rb' => "puts 1\n")
      status = nil

      expect { status = run_cli(Umarell::Request.new(**selection, files: ['a.rb'], strict: true)) }
        .to output(/^shellcheck +skipped  no supported files$/).to_stdout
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

      expect { run_cli(Umarell::Request.new) }.to output(/^trufflehog +skipped  no changed files$/).to_stdout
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

    it 'finds the shell scripts of a project in a subfolder when the git configuration prints full names' do
      write_files('app/bin/greet' => "#!/bin/sh\n")
      commit_all
      git('config', 'grep.fullName', 'true')

      run_cli(Umarell::Request.new(project: 'app'))

      expect(Umarell::Command).to have_received(:new).with('shellcheck', ['bin/greet'], chdir: 'app')
    end

    it 'finds the shell scripts when the git configuration colours every output' do
      write_files('bin/greet' => "#!/bin/sh\n")
      commit_all
      git('config', 'color.ui', 'always')

      run_cli(Umarell::Request.new)

      expect(Umarell::Command).to have_received(:new).with('shellcheck', ['bin/greet'], chdir: './')
    end

    it 'leaves the shell scripts of a submodule out when the git configuration recurses into it' do
      write_files('bin/greet' => "#!/bin/sh\n", 'gem/bin/build' => "#!/bin/sh\n",
                  '.gitmodules' => "[submodule \"gem\"]\n  path = gem\n  url = ./gem\n")
      Dir.chdir('gem') { init_repository && commit_all }
      commit_all
      git('config', 'submodule.gem.url', './gem')
      git('config', 'submodule.recurse', 'true')

      run_cli(Umarell::Request.new)

      expect(Umarell::Command).to have_received(:new).with('shellcheck', ['bin/greet'], chdir: './')
    end

    it 'skips shellcheck when the project has no shell script' do
      write_files('a.rb' => '')
      commit_all

      expect { run_cli(Umarell::Request.new(strict: true)) }
        .to output(/^shellcheck +skipped  no supported files$/).to_stdout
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

    it 'runs biome on the tracked scripts and stylesheets' do
      write_files('app/javascript/a.js' => '', 'app/assets/b.scss' => '', 'icon.svg' => '', 'a.rb' => '')
      commit_all
      write_files('c.js' => '')

      run_cli(Umarell::Request.new)

      expect(Umarell::Command).to have_received(:new).with(
        'biome',
        %w[lint --diagnostic-level=error --max-diagnostics=none --no-errors-on-unmatched
           --css-parse-tailwind-directives=true app/assets/b.scss app/javascript/a.js], chdir: './'
      )
    end

    it 'leaves vendored scripts out of biome and reads Tailwind when the project has no Biome configuration' do
      write_files('app/javascript/a.js' => '', 'vendor/javascript/pin.js' => '')
      commit_all

      run_cli(Umarell::Request.new)

      expect(Umarell::Command).to have_received(:new).with(
        'biome',
        %w[lint --diagnostic-level=error --max-diagnostics=none --no-errors-on-unmatched
           --css-parse-tailwind-directives=true app/javascript/a.js], chdir: './'
      )
    end

    it "leaves the files and the flags to the project's Biome configuration" do
      write_files('app/javascript/a.js' => '', 'vendor/javascript/pin.js' => '', 'biome.json' => '{}')
      commit_all

      run_cli(Umarell::Request.new)

      expect(Umarell::Command).to have_received(:new).with(
        'biome',
        %w[lint --diagnostic-level=error --max-diagnostics=none --no-errors-on-unmatched
           app/javascript/a.js vendor/javascript/pin.js], chdir: './'
      )
    end

    it "runs the biome of the project's node_modules" do
      install_locally('biome')
      write_files('a.js' => '')
      commit_all

      run_cli(Umarell::Request.new)

      expect(Umarell::Command).to have_received(:new)
        .with(File.join(Dir.pwd, 'node_modules/.bin/biome'), include('a.js'), chdir: './')
    end

    it "runs the project's biome when none is on the PATH" do
      allow(Umarell::Command).to receive(:installed?).and_return(false)
      install_locally('biome')
      write_files('a.js' => '')
      commit_all

      expect { run_cli(Umarell::Request.new(only: ['biome'])) }.to output(/^biome +passed/).to_stdout
    end

    it 'runs herb-lint on the project folder' do
      write_files('an_app/Gemfile' => '', 'an_app/app/views/a.html.erb' => '')
      commit_all

      run_cli(Umarell::Request.new(project: 'an_app'))

      expect(Umarell::Command).to have_received(:new).with('herb-lint', %w[--log-level error .], chdir: 'an_app')
    end

    it 'skips herb-lint when a .herb.yml above the project excludes all its templates' do
      write_files('.herb.yml' => "linter:\n  exclude: ['shop/**/*']\n", 'shop/a.html.erb' => '')
      commit_all

      expect { run_cli(Umarell::Request.new(project: 'shop')) }
        .to output(/^herb-lint +skipped  no supported files$/).to_stdout
      expect(Umarell::Command).not_to have_received(:new).with('herb-lint', any_args)
    end

    it 'skips herb-lint in a project with no template Herb would lint' do
      write_files('a.rb' => '', 'vendor/x/v.html.erb' => '')
      commit_all

      expect { run_cli(Umarell::Request.new) }.to output(/^herb-lint +skipped  no supported files$/).to_stdout
      expect(Umarell::Command).not_to have_received(:new).with('herb-lint', any_args)
    end

    it 'follows a Biome configuration in a folder above the project' do
      write_files('biome.jsonc' => '{}', 'app/vendor/x.js' => '')
      commit_all

      run_cli(Umarell::Request.new(project: 'app'))

      expect(Umarell::Command).to have_received(:new).with(
        'biome', %w[lint --diagnostic-level=error --max-diagnostics=none --no-errors-on-unmatched vendor/x.js],
        chdir: 'app'
      )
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

    it 'hands biome only the scripts and stylesheets' do
      run_cli(Umarell::Request.new(files: ['app/a.ts', '.eslintrc.cjs', 'a.rb'], selection: :targets))

      expect(Umarell::Command).to have_received(:new).with(
        'biome',
        %w[lint --diagnostic-level=error --max-diagnostics=none --no-errors-on-unmatched
           --css-parse-tailwind-directives=true app/a.ts .eslintrc.cjs], chdir: './'
      )
    end

    it "lists biome's findings" do
      found = success.with(status: 1, stdout: fixture('biome.json'))
      request = Umarell::Request.new(files: ['app/javascript/a.js'], selection: :targets, only: ['biome'],
                                     format: :compact)
      status = nil

      expect { status = run_cli(request, 'biome' => found) }.to output(
        include('app/javascript/a.js:2: (lint/suspicious/noDebugger) ' \
                'This is an unexpected use of the debugger statement.')
      ).to_stdout
      expect(status).to eq(1)
      expect(Umarell::Command).to have_received(:new)
        .with('biome', include('--reporter=rdjson'), chdir: './')
    end

    it "fixes biome's findings with --write" do
      run_cli(Umarell::Request.new(files: ['a.js'], selection: :targets, autofix: true))

      expect(Umarell::Command).to have_received(:new).with('biome', include('--write'), chdir: './')
    end

    it 'hands herb-lint the selected templates Herb would lint' do
      write_files('.herb.yml' => <<~YAML)
        files:
          exclude: ['app/legacy', 'app/mailers/**']
        linter:
          exclude: ['app/views/admin/**/*']
      YAML
      files = %w[app/views/a.html.erb vendor/x/v.html.erb a.rb app/views/admin/b.html.erb app/legacy/c.html.erb
                 app/mailers/user/d.html.erb]

      run_cli(Umarell::Request.new(files:, selection: :targets))

      expect(Umarell::Command).to have_received(:new)
        .with('herb-lint', %w[--log-level error app/views/a.html.erb], chdir: './')
    end

    it 'keeps the arguments of .umarell.yml for herb-lint' do
      write_files('.umarell.yml' => "herb-lint:\n  arguments: ['--no-color']\n")

      run_cli(Umarell::Request.for('./', files: ['app/views/a.html.erb'], selection: :targets))

      expect(Umarell::Command).to have_received(:new)
        .with('herb-lint', %w[--no-color --log-level error app/views/a.html.erb], chdir: './')
    end

    it 'skips herb-lint when every selected template is excluded' do
      write_files('.herb.yml' => "linter:\n  exclude: ['app/views/admin/**/*']\n")

      expect { run_cli(Umarell::Request.new(files: ['app/views/admin/b.html.erb'], selection: :targets)) }
        .to output(/^herb-lint +skipped  no supported files$/).to_stdout
      expect(Umarell::Command).not_to have_received(:new).with('herb-lint', any_args)
    end

    it 'lists with herb-lint only errors when .herb.yml sets no level' do
      expect(herb_lint_arguments).to eq(%w[--log-level error a.html.erb])
    end

    it 'lists with herb-lint what fails the run at the level .herb.yml sets' do
      write_files('.herb.yml' => "linter:\n  failLevel: warning\n")

      expect(herb_lint_arguments).to eq(%w[--log-level warning a.html.erb])
    end

    it 'leaves what herb-lint lists to a .herb.yml that sets it' do
      write_files('.herb.yml' => "linter:\n  logLevel: info\n")

      expect(herb_lint_arguments).to eq(%w[a.html.erb])
    end

    it "lists herb-lint's findings" do
      found = success.with(status: 1, stdout: fixture('herb_lint.json'))
      request = Umarell::Request.new(files: ['app/views/a.html.erb'], selection: :targets, only: ['herb-lint'],
                                     format: :compact)
      status = nil

      expect { status = run_cli(request, 'herb-lint' => found) }.to output(
        include("app/views/a.html.erb:1: (parser-no-errors) Opening tag `<div>` at (1:1) doesn't have a matching")
      ).to_stdout
      expect(status).to eq(1)
      expect(Umarell::Command).to have_received(:new).with('herb-lint', include('--json'), chdir: './')
    end

    it 'runs herb-lint once for each folder it takes as its root' do
      write_files('app/views/a.html.erb' => '', 'engines/blog/README.md' => '',
                  'engines/blog/app/views/b.html.erb' => '', 'engines/blog/vendor/c.html.erb' => '')
      files = %w[engines/blog/app/views/b.html.erb app/views/a.html.erb engines/blog/vendor/c.html.erb]

      run_cli(Umarell::Request.new(files:, selection: :targets, only: ['herb-lint']))

      expect(Umarell::Command).to have_received(:new)
        .with('herb-lint', %w[--log-level error app/views/b.html.erb], chdir: File.expand_path('engines/blog'))
      expect(Umarell::Command).to have_received(:new)
        .with('herb-lint', %w[--log-level error app/views/a.html.erb], chdir: './')
    end

    it 'names the file of a herb-lint finding from the project when Herb names it from a folder below' do
      write_files('engines/blog/README.md' => '', 'engines/blog/app/views/a.html.erb' => '')
      found = success.with(status: 1, stdout: fixture('herb_lint.json'))
      request = Umarell::Request.new(files: ['engines/blog/app/views/a.html.erb'], selection: :targets,
                                     only: ['herb-lint'], format: :compact)

      expect { run_cli(request, 'herb-lint' => found) }
        .to output(%r{^engines/blog/app/views/a\.html\.erb:1: \(parser-no-errors\)}).to_stdout
    end

    it "says in a text run which folder herb-lint's file names start from" do
      write_files('engines/blog/README.md' => '', 'engines/blog/a.html.erb' => '', 'a.html.erb' => '')
      found = success.with(status: 1, stdout: "a.html.erb:1:5\n")
      request = Umarell::Request.new(files: %w[engines/blog/a.html.erb a.html.erb], selection: :targets,
                                     only: ['herb-lint'])

      expect { run_cli(request, 'herb-lint' => found) }.to output(
        %r{s\na\.html\.erb:1:5\nFile names below start from engines/blog\na\.html\.erb:1:5$}
      ).to_stdout
    end

    it 'follows a .herb.yml in a folder above the project' do
      write_files('.herb.yml' => "linter:\n  failLevel: warning\n  exclude: ['shop/old/**/*']\n",
                  'shop/Gemfile' => '', 'shop/a.html.erb' => '', 'shop/old/b.html.erb' => '')
      request = Umarell::Request.new(files: %w[a.html.erb old/b.html.erb], selection: :targets, only: ['herb-lint'])

      Dir.chdir('shop') { run_cli(request) }

      expect(Umarell::Command).to have_received(:new)
        .with('herb-lint', %w[--log-level warning shop/a.html.erb], chdir: Dir.pwd)
    end

    it "fixes herb-lint's findings with --fix" do
      run_cli(Umarell::Request.new(files: ['a.html.erb'], selection: :targets, autofix: true))

      expect(Umarell::Command).to have_received(:new).with('herb-lint', include('--fix'), chdir: './')
    end

    def herb_lint_arguments
      arguments = nil
      run_cli(Umarell::Request.new(files: ['a.html.erb'], selection: :targets, only: ['herb-lint']))
      expect(Umarell::Command).to have_received(:new)
        .with('herb-lint', satisfy { |list| arguments = list }, chdir: './')
      arguments
    end
  end

  context 'without a git repository' do
    it 'skips the tools that select files with git' do
      expect { run_cli(Umarell::Request.new) }.to output(
        /^trufflehog +skipped  not a git repository$.*^shellcheck +skipped  not a git repository$/m
      ).to_stdout
    end

    it 'fails them when strict' do
      status = nil

      expect { status = run_cli(Umarell::Request.new(strict: true)) }
        .to output(/umarell: not a git repository\n.*^trufflehog +failed/m).to_stdout
      expect(status).to eq(1)
    end
  end

  context 'with GitHub workflows' do
    it 'runs actionlint on the workflows, and zizmor on the dependabot file and the composite actions too' do
      write_files('.github/workflows/ci.yml' => '', '.github/workflows/release.yaml' => '', '.github/a.yml' => '',
                  '.github/dependabot.yml' => '', '.github/actions/setup/action.yml' => '')
      files = %w[.github/workflows/ci.yml .github/workflows/release.yaml]

      run_cli(Umarell::Request.new)

      expect(Umarell::Command).to have_received(:new).with(
        'actionlint', ['-ignore', 'reusable workflow call "\$/', '-ignore', 'specifying action "\$/',
                       *files], chdir: './'
      )
      expect(Umarell::Command).to have_received(:new).with(
        'zizmor', ['--offline', '.github/actions/setup/action.yml', '.github/dependabot.yml', *files], chdir: './'
      )
    end

    it 'runs zizmor on a project with only a dependabot file' do
      write_files('.github/dependabot.yml' => '')

      expect { run_cli(Umarell::Request.new) }
        .to output(/^actionlint +skipped  no supported files$/).to_stdout
      expect(Umarell::Command).to have_received(:new)
        .with('zizmor', %w[--offline .github/dependabot.yml], chdir: './')
    end

    it 'gives zizmor the selected files it audits' do
      files = %w[.github/dependabot.yml .github/actions/action.yml .github/actions/setup/action.yml]

      run_cli(Umarell::Request.new(files: [*files, 'config/action.yml'], selection: :modified))

      expect(Umarell::Command).to have_received(:new).with('zizmor', ['--offline', *files], chdir: './')
    end

    it 'leaves out a selected file in a subfolder of the workflows, as on the whole project' do
      files = %w[.github/workflows/ci.yml .github/workflows/old/ci.yml]

      run_cli(Umarell::Request.new(files:, selection: :modified))

      expect(Umarell::Command).to have_received(:new).with(
        'actionlint', ['-ignore', 'reusable workflow call "\$/', '-ignore', 'specifying action "\$/',
                       '.github/workflows/ci.yml'], chdir: './'
      )
    end

    it 'skips them when the project has no workflow' do
      expect { run_cli(Umarell::Request.new) }.to output(
        /^actionlint +skipped  no supported files$.*^zizmor +skipped  no supported files$/m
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

    it 'aborts on a coverage report that is not a path' do
      write_files('.umarell.yml' => "coverage:\n  report: [a]\n")

      expect { Umarell::Request.for('./') }.to abort_with(/report is not a path/)
    end

    it 'aborts on optional under a tool that needs no binary' do
      write_files('.umarell.yml' => "rubocop:\n  optional: true\n")

      expect { Umarell::Request.for('./') }.to abort_with(/unknown key/)
    end

    it 'names the tools that can be optional as the table does' do
      expect(Umarell::Config::EXTERNAL).to eq(Umarell::TOOLS.select(&:binary).map(&:name))
    end

    it 'names the tools that take arguments as the table does' do
      own_checks = Umarell::TOOLS.select { |tool| tool.parser == Umarell::Tool::DEFAULTS[:parser] }

      expect(Umarell::Config::COMMANDS).to eq((Umarell::TOOLS - own_checks).map(&:name))
    end

    it 'aborts on arguments that are not a list' do
      write_files('.umarell.yml' => "brakeman:\n  arguments: --ensure-latest\n")

      expect { Umarell::Request.for('./') }.to abort_with(/arguments is not a list of arguments/)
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
        .to output(/Smells: 6, the limit is 6\n.*^qlty +passed/m).to_stdout
      expect(status).to eq(0)
    end

    it 'skips qlty when .umarell.yml sets no limit' do
      write_files('.umarell.yml' => "mutations:\n  workers: 2\n")

      expect { run_cli(Umarell::Request.for('./', only: ['qlty'], strict: true)) }
        .to output(/^qlty +skipped  no limit set in \.umarell\.yml$/).to_stdout
    end

    it 'checks the whole tree for a file target' do
      write_files('.umarell.yml' => "qlty:\n  limits:\n    smells: 1\n")
      status = nil

      expect { status = run_cli(Umarell::Request.for('./', only: ['qlty'], files: ['a.rb'], selection: :targets), qlty) }
        .to output(/Smells: 6, the limit is 1 \(5 over\)\n.*^qlty +failed/m).to_stdout
      expect(status).to eq(1)
    end

    it 'checks the whole tree with --changed' do
      write_files('.umarell.yml' => "qlty:\n  limits:\n    smells: 1\n")
      status = nil

      expect { status = run_cli(Umarell::Request.for('./', only: ['qlty'], files: ['a.rb'], selection: :changed), qlty) }
        .to output(/Smells: 6, the limit is 1 \(5 over\)\n.*^qlty +failed/m).to_stdout
      expect(status).to eq(1)
    end

    it 'checks the whole tree when a change only deletes files' do
      write_files('.umarell.yml' => "qlty:\n  limits:\n    smells: 1\n")
      deletion = Umarell::Request.for('./', only: ['qlty'], deleted: ['a.rb'], selection: :modified)
      status = nil

      expect { status = run_cli(deletion, qlty) }
        .to output(/Smells: 6, the limit is 1 \(5 over\)\n.*^qlty +failed/m).to_stdout
      expect(status).to eq(1)
    end

    it 'skips qlty with --changed when .umarell.yml sets no limit' do
      expect { run_cli(Umarell::Request.for('./', only: ['qlty'], files: ['a.rb'], selection: :changed)) }
        .to output(/^qlty +skipped  no limit set in \.umarell\.yml$/).to_stdout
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
.*^smells  advisory  0\.0s\n\z/m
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
        .to output(/^smells +skipped  runs only on selected files$/).to_stdout
    end

    it 'skips smells without a Qlty configuration, strict or not' do
      write_files('b.rb' => '')

      [true, false].each do |strict|
        expect { run_cli(request.with(strict:)) }.to output(%r{^smells +skipped  no \.qlty/qlty\.toml$}).to_stdout
      end
    end

    it 'fails smells when Qlty exits with an error' do
      edit_a_committed_file
      status = nil

      expect { status = run_cli(request, 'qlty' => success.with(status: 99, stderr: "Failed to get entries\n")) }
        .to output(/Failed to get entries\n.*^smells +failed/m).to_stdout
      expect(status).to eq(1)
    end

    it "runs both reek passes of smells with umarell's config" do
      FileUtils.rm('.reek.yml')
      FileUtils.mkdir_p('app')
      edit_a_committed_file

      run_cli(request, results)

      expect(Umarell::Command).to have_received(:new).with('reek', include('--config'), chdir: '.')
      expect(Umarell::Command).to have_received(:new)
        .with('reek', include('--config'), chdir: include('umarell-base')).at_least(:once)
    end

    it 'runs the Qlty and reek commands of both trees at the same time' do
      edit_a_committed_file
      started = Queue.new
      wait_for_all = lambda do |*|
        started << true
        Timeout.timeout(5) { sleep 0.01 until started.size == 4 }
        none
      end

      expect { run_cli(request, 'qlty' => wait_for_all, 'reek' => wait_for_all) }
        .to output(/^smells +passed/).to_stdout
    end

    def edit_a_committed_file
      init_repository
      write_files('.qlty/qlty.toml' => '', 'b.rb' => 'committed')
      commit_all
      write_files('b.rb' => 'edited')
    end
  end

  context 'with the duplicated blocks a change adds' do
    let(:request) do
      Umarell::Request.for('./', only: ['jscpd'], files: ['app/views/users/_new.html.erb'], selection: :changed)
    end
    let(:jscpd) { jscpd_of('jscpd 5.5.0') }
    let(:results) { { 'jscpd' => jscpd } }
    let(:configurations) { [] }

    it 'lists the duplicated blocks of the selected files as advisory' do
      copy_a_committed_template
      output = nil
      status = nil

      expect { status = run_cli(request, results) }.to output(satisfy { |text| output = text }).to_stdout
      expect(output).to include(
        "\napp/views/users/_new.html.erb:1: (exact) 15 lines repeated in app/views/posts/_card.html.erb:1\n" \
        "Duplicated blocks added since main: 1, advisory\n"
      ).and match(/^jscpd  advisory  0\.0s$/)
      expect(output).not_to include('c.css')
      expect(status).to eq(0)
    end

    it 'puts them in the JSON document' do
      copy_a_committed_template

      expect(document { run_cli(request.with(format: :json), results) }).to include(
        'tools' => [{ 'name' => 'jscpd', 'status' => 'advisory', 'seconds' => 0.0 }],
        'offenses' => [{ 'tool' => 'jscpd', 'file' => 'app/views/users/_new.html.erb', 'line' => 1, 'rule' => 'exact',
                         'message' => '15 lines repeated in app/views/posts/_card.html.erb:1' }]
      )
    end

    it 'compares with the base in a folder outside the project' do
      base = copy_a_committed_template

      arguments = jscpd_arguments

      expect(arguments.each_cons(2)).to include(['--baseline-from-ref', base], ['--output', include('umarell-jscpd')])
      expect(arguments.last).to eq('.')
      expect(git_status).to eq(['?? app/views/users/_new.html.erb'])
    end

    it 'skips jscpd on a whole-project run' do
      expect { run_cli(request.with(files: [], selection: :project)) }
        .to output(/^jscpd +skipped  runs only on selected files$/).to_stdout
      expect(Umarell::Command).not_to have_received(:new)
    end

    it 'fails jscpd when it exits with an error' do
      copy_a_committed_template
      broken = jscpd_of('jscpd 5.5.0') { success.with(status: 1, stderr: "Error: boom\n") }
      status = nil

      expect { status = run_cli(request, 'jscpd' => broken) }
        .to output(/^Error: boom\n.*^jscpd +failed/m).to_stdout
      expect(status).to eq(1)
    end

    it "runs the jscpd of the project's node_modules" do
      copy_a_committed_template
      install_locally('jscpd')
      program = File.join(Dir.pwd, 'node_modules/.bin/jscpd')

      run_cli(request, program => jscpd)

      expect(Umarell::Command).to have_received(:new).with(program, include('--baseline-from-ref'), chdir: './')
    end

    it 'brings its defaults to a project without a jscpd configuration' do
      copy_a_committed_template

      expect(jscpd_arguments.each_cons(2)).to include(
        %w[--min-tokens 100], %w[--format erb,markup,css,scss], ['--ignore', '**/*.svg,**/*.xml']
      )
    end

    it 'leaves to .jscpd.json what it sets' do
      copy_a_committed_template
      write_files('.jscpd.json' => '{"minTokens": 30, "format": ["haml"]}')

      arguments = jscpd_arguments

      expect(arguments).to include('--ignore')
      expect(arguments).not_to include('--min-tokens')
      expect(arguments).not_to include('--format')
    end

    it 'reads the jscpd key of package.json' do
      copy_a_committed_template
      write_files('package.json' => '{"jscpd": {"ignore": ["**/x/**"]}}')

      arguments = jscpd_arguments

      expect(arguments).to include('--min-tokens')
      expect(arguments).not_to include('--ignore')
    end

    it 'hands jscpd a copy of .jscpd.json without the keys that break the row' do
      copy_a_committed_template
      write_files('.jscpd.json' => <<~JSON)
        {"reportName": "clones", "baseline": "b.json", "failOnNewClones": 0, "failOnEmpty": true, "absolute": true,
         "deadCode": true, "minTokens": 30, "ignore": ["città/**"]}
      JSON

      expect(configuration_handed_over).to eq('minTokens' => 30, 'ignore' => ['città/**'])
    end

    it 'hands jscpd a copy of the jscpd key of package.json, whichever way it spells the keys' do
      copy_a_committed_template
      write_files('package.json' => <<~JSON)
        {"jscpd": {"report-name": "clones", "fail-on-new-clones": 0, "fail-on-empty": true, "dead-code": true,
                   "ignore": ["**/x/**"]}}
      JSON

      expect(configuration_handed_over).to eq('ignore' => ['**/x/**'])
    end

    it 'leaves jscpd to read a configuration it can work with' do
      copy_a_committed_template
      write_files('.jscpd.json' => '{"minTokens": 30}')

      expect(jscpd_arguments).not_to include('--config')
    end

    it 'runs jscpd on .rhtml and .xhtml files' do
      copy_a_committed_template
      write_files('a.rhtml' => 'card', 'a.xhtml' => 'card')

      %w[a.rhtml a.xhtml].each do |file|
        expect { run_cli(request.with(files: [file]), results) }.to output(/^jscpd +passed/).to_stdout
      end
    end

    it 'skips jscpd when no selected file is markup or a stylesheet' do
      write_files('a.rb' => '')

      [true, false].each do |strict|
        expect { run_cli(request.with(files: ['a.rb'], strict:)) }
          .to output(/^jscpd +skipped  no supported files$/).to_stdout
      end
    end

    it 'checks every selected file when .jscpd.json names the formats' do
      copy_a_committed_template
      write_files('a.rb' => '', '.jscpd.json' => '{"format": ["ruby"]}')

      run_cli(request.with(files: ['a.rb']), results)

      expect(Umarell::Command).to have_received(:new).with('jscpd', include('--baseline-from-ref'), chdir: './')
    end

    it 'skips a jscpd that cannot compare with the base' do
      copy_a_committed_template
      status = nil

      expect { status = run_cli(request, 'jscpd' => jscpd_of('4.3.1')) }.to output(
        %r{^jscpd +skipped  jscpd 5\.5\.0 or newer is not installed: https://jscpd\.dev/start/installation$}
      ).to_stdout
      expect(status).to eq(0)
      expect(Umarell::Command).not_to have_received(:new).with('jscpd', include('--baseline-from-ref'), any_args)
    end

    it 'fails an old jscpd when strict' do
      copy_a_committed_template
      status = nil

      expect { status = run_cli(request.with(strict: true), 'jscpd' => jscpd_of('4.3.1')) }
        .to output(/^jscpd +failed/).to_stdout
      expect(status).to eq(1)
    end

    it 'runs a jscpd newer than the one it needs' do
      copy_a_committed_template

      expect { run_cli(request, 'jscpd' => jscpd_of('jscpd 5.10.0')) }.to output(/^jscpd +advisory/).to_stdout
    end

    # A jscpd that prints this version, and scans as the block says or writes the recorded report
    def jscpd_of(version, &scan)
      scan ||= method(:write_report)
      lambda do |arguments, _options|
        arguments == ['--version'] ? success.with(stdout: "#{version}\n") : scan.call(arguments)
      end
    end

    def write_report(arguments)
      File.write(File.join(arguments[arguments.index('--output') + 1], 'jscpd-report.json'), fixture('jscpd.json'))
      success
    end

    # What the scan of the selected files is called with
    def jscpd_arguments
      arguments = nil
      run_cli(request, results)
      expect(Umarell::Command).to have_received(:new)
        .with('jscpd', satisfy { |list| arguments = list if list.include?('--output') }, chdir: './')
      arguments
    end

    # The configuration file jscpd is given
    def configuration_handed_over
      run_cli(request, 'jscpd' => jscpd_of('jscpd 5.5.0') { |arguments| keep_configuration(arguments) })
      JSON.parse(configurations.first)
    end

    # Read while jscpd runs: the folder that holds the file goes away afterwards
    def keep_configuration(arguments)
      configurations << File.read(arguments[arguments.index('--config') + 1])
      write_report(arguments)
    end

    # Leaves an untracked copy on a branch that is one commit ahead of main; returns the commit it forked from
    def copy_a_committed_template
      base = commit_two_templates
      git('checkout', '--quiet', '-b', 'copy')
      commit_all
      write_files('app/views/users/_new.html.erb' => 'card')
      base
    end

    def commit_two_templates
      init_repository
      write_files('app/views/posts/_card.html.erb' => 'card', 'app/views/users/_card.html.erb' => 'card')
      commit_all
    end
  end

  context 'with VCR cassettes' do
    let(:request) { Umarell::Request.new(only: ['cassettes']) }

    before { init_repository }

    it 'lists a credential header recorded without a placeholder, as advisory' do
      write_cassette('spec/cassettes/a.yml', sent: { 'Authorization' => ['Bearer abc123'] })
      status = nil

      expect { status = run_cli(request) }.to output(
        include("\nspec/cassettes/a.yml: (credential-header) request header Authorization is recorded, filter it\n" \
                "Cassette offenses: 1\n", 'cassettes: advisory').and(match(/\A(?!.*abc123)/m))
      ).to_stdout
      expect(status).to eq(0)
    end

    it 'passes when every credential header holds a placeholder' do
      write_cassette('spec/cassettes/a.yml', sent: { 'Authorization' => ['Bearer <TOKEN>'],
                                                     'X-Api-Key' => ['<API KEY>'], 'Accept' => ['*/*'] })

      expect { run_cli(request) }.to output(/^cassettes +passed/).to_stdout
    end

    it 'lists a credential recorded in a request URI, without printing it' do
      write_cassette('spec/cassettes/a.yml', uri: 'https://x.test/v1?page=2&api_key=abc123&page_token=')

      expect { run_cli(request) }.to output(
        include("\nspec/cassettes/a.yml: (credential-parameter) request URI parameter api_key is recorded, " \
                "filter it\nCassette offenses: 1\n").and(match(/\A(?!.*abc123)/m))
      ).to_stdout
    end

    it 'passes when every credential in a request URI is a placeholder, URL-encoded or not' do
      write_cassette('spec/cassettes/a.yml', uri: 'https://<HOST>/v1?api_key=<API_KEY>&token=%3CTOKEN%3E&q=100%')

      expect { run_cli(request) }.to output(/^cassettes +passed/).to_stdout
    end

    it 'lists a credential header that holds a secret beside a placeholder' do
      write_cassette('spec/cassettes/a.yml', sent: { 'Authorization' => ['Bearer realsecret <FILTERED>'] })

      expect { run_cli(request) }.to output(
        include('(credential-header) request header Authorization is recorded, filter it')
          .and(match(/\A(?!.*realsecret)/m))
      ).to_stdout
    end

    it 'lists a URI parameter that holds a secret between two encoded placeholders' do
      write_cassette('spec/cassettes/a.yml', uri: 'https://x.test/v1?api_key=%3CA%3Esecret%3CB%3E')

      expect { run_cli(request) }
        .to output(include('(credential-parameter) request URI parameter api_key is recorded')).to_stdout
    end

    it 'reports a cassette it cannot load as plain data' do
      write_cassette('spec/cassettes/a.yml')
      tagged = File.read('spec/cassettes/a.yml').sub('response:', 'response: !ruby/hash:Hash')
      write_files('spec/cassettes/a.yml' => tagged)

      expect(offenses_of(request)).to match([a_hash_including('rule' => 'unreadable')])
    end

    it 'lists a recorded Set-Cookie and a response with status 0' do
      write_cassette('spec/cassettes/a.yml', received: { 'Set-Cookie' => ['a=b'] }, code: 0)

      expect(offenses_of(request)).to contain_exactly(
        a_hash_including('rule' => 'set-cookie', 'line' => nil), a_hash_including('rule' => 'status-0', 'line' => nil)
      )
    end

    it 'lists a cassette with no interactions' do
      write_files('spec/cassettes/a.yml' => "---\nhttp_interactions: []\n")

      expect(offenses_of(request)).to match([a_hash_including('rule' => 'no-interactions')])
    end

    it 'checks only the cassettes among the selected files' do
      write_cassette('spec/cassettes/a.yml', sent: { 'Authorization' => ['abc123'] })
      write_files('config/settings.yml' => "a: 1\n", 'a.rb' => '')
      files = %w[spec/cassettes/a.yml config/settings.yml a.rb]

      expect(offenses_of(request.with(files:, selection: :targets)))
        .to match([a_hash_including('file' => 'spec/cassettes/a.yml')])
    end

    it 'finds a cassette git does not track yet or treats as binary' do
      write_files('.gitattributes' => "*.yml -diff\n")
      write_cassette('committed.yml', sent: { 'Authorization' => ['abc123'] })
      commit_all
      write_cassette('untracked.yml', sent: { 'Authorization' => ['abc123'] })

      expect(offenses_of(request)).to contain_exactly(a_hash_including('file' => 'committed.yml'),
                                                      a_hash_including('file' => 'untracked.yml'))
    end

    it 'finds a cassette git tracks in a folder it ignores' do
      write_files('.gitignore' => "cassettes/\n")
      write_cassette('cassettes/a.yml', sent: { 'Authorization' => ['abc123'] })
      git('add', '-f', 'cassettes/a.yml')
      commit_all

      expect(offenses_of(request)).to match([a_hash_including('file' => 'cassettes/a.yml')])
    end

    it 'checks a cassette named with a leading ./' do
      write_cassette('a.yml', sent: { 'Authorization' => ['abc123'] })

      expect(offenses_of(request.with(files: ['./a.yml'], selection: :targets)))
        .to match([a_hash_including('file' => './a.yml', 'rule' => 'credential-header')])
    end

    it 'finds the cassettes whatever the git configuration says' do
      write_cassette('app/a.yml', sent: { 'Authorization' => ['abc123'] })
      git('config', 'submodule.recurse', 'true')
      git('config', 'grep.patternType', 'fixed')
      git('config', 'grep.fullName', 'true')
      git('config', 'color.ui', 'always')

      expect(offenses_of(request.with(project: 'app')))
        .to match([a_hash_including('file' => 'a.yml', 'rule' => 'credential-header')])
    end

    it 'fails the run on a finding when .umarell.yml says cassettes is not advisory' do
      write_files('.umarell.yml' => "cassettes:\n  advisory: false\n")
      write_cassette('spec/cassettes/a.yml', sent: { 'Authorization' => ['Bearer abc123'] })
      failing = Umarell::Request.for('./', only: ['cassettes'])
      selected = failing.with(files: ['spec/cassettes/a.yml'], selection: :changed)
      status = nil

      expect { status = run_cli(failing) }
        .to output(/Cassette offenses: 1\n.*^cassettes  failed  0\.0s$/m).to_stdout
      expect(status).to eq(1)
      expect { run_cli(failing.with(format: :github)) }
        .to output(%r{^::error file=spec/cassettes/a\.yml}).to_stdout
      expect { status = run_cli(selected.with(format: :compact)) }.to output(/cassettes: failed/).to_stdout
      expect(status).to eq(1)
      expect(run_cli(selected.with(selection: :modified))).to eq(1)
      expect(run_cli(selected.with(selection: :targets))).to eq(1)
      expect(document { run_cli(failing.with(format: :json)) }.fetch('tools'))
        .to eq([{ 'name' => 'cassettes', 'status' => 'failed', 'seconds' => 0.0 }])
    end

    # Writes a cassette of one exchange: its URI, its sent and received headers, and its status code
    def write_cassette(path, **exchange)
      { uri: 'https://x.test/', sent: {}, received: {}, code: 200, **exchange } => { uri:, sent:, received:, code: }
      interaction = { 'request' => { 'method' => 'get', 'uri' => uri, 'headers' => sent },
                      'response' => { 'status' => { 'code' => code }, 'headers' => received } }
      write_files(path => { 'http_interactions' => [interaction] }.to_yaml)
    end
  end

  context 'with a package-lock.json' do
    let(:request) { Umarell::Request.new(only: ['npm-lockfile'], format: :json) }
    let(:public_package) do
      { 'version' => '1.3.0', 'resolved' => 'https://registry.npmjs.org/left-pad/-/left-pad-1.3.0.tgz',
        'integrity' => 'sha512-a' }
    end
    let(:private_package) { public_package.merge('resolved' => 'https://npm.acme.test/left-pad/-/left-pad-1.3.0.tgz') }

    it 'passes a lockfile whose packages come from the npm registry with an integrity' do
      write_lockfile(
        'node_modules/left-pad' => public_package, 'packages/ws' => { 'version' => '1.0.0' },
        'node_modules/ws' => { 'resolved' => 'packages/ws', 'link' => true },
        'node_modules/npm/node_modules/abbrev' => { 'version' => '3.0.1', 'inBundle' => true },
        'node_modules/local' => { 'version' => '1.0.0', 'resolved' => 'file:local.tgz' },
        'node_modules/forked' => { 'resolved' => 'git+ssh://git@github.com/acme/forked.git#0a1b2c' }
      )

      expect(status_and_offenses).to eq([0, []])
    end

    it 'fails on a package from another host' do
      write_lockfile('node_modules/left-pad' => public_package,
                     'node_modules/evil' => public_package.merge('resolved' => 'https://evil.test/evil-1.0.0.tgz'))

      expect(status_and_offenses).to match(
        [1, [{ 'tool' => 'npm-lockfile', 'file' => 'package-lock.json', 'line' => 13, 'rule' => 'foreign-host',
               'message' => include('node_modules/evil', 'https://evil.test/evil-1.0.0.tgz') }]]
      )
    end

    it 'fails on a bundled package that npm downloads from another host' do
      write_lockfile('node_modules/evil' =>
        public_package.merge('resolved' => 'https://evil.test/evil-1.0.0.tgz', 'inBundle' => true))

      expect(status_and_rules).to eq([1, ['foreign-host']])
    end

    it 'fails on a package fetched over HTTP' do
      write_lockfile('node_modules/left-pad' =>
        public_package.merge('resolved' => 'http://registry.npmjs.org/left-pad/-/left-pad-1.3.0.tgz'))

      expect(status_and_rules).to eq([1, ['insecure-url']])
    end

    it 'fails on a package without an integrity' do
      write_lockfile('node_modules/left-pad' => public_package.except('integrity'))

      expect(status_and_rules).to eq([1, ['no-integrity']])
    end

    it 'fails on a lockfile it cannot read' do
      write_files('package-lock.json' => 'not json')

      expect(status_and_rules).to eq([1, ['unreadable']])
    end

    it 'fails on a lockfile of version 1' do
      write_files('package-lock.json' => '{"lockfileVersion": 1, "dependencies": {}}')

      expect(status_and_rules).to eq([1, ['unsupported']])
    end

    it 'passes the packages of the registry .npmrc sets, and of the npm registry' do
      write_files('.npmrc' => "registry=https://npm.acme.test/\n")
      write_lockfile('node_modules/left-pad' => private_package, 'node_modules/right-pad' => public_package)

      expect(status_and_offenses).to eq([0, []])
    end

    it 'passes the packages of a registry .npmrc sets before a comment' do
      write_files('.npmrc' => "registry=https://npm.acme.test/ ; main\n@acme:registry=https://ui.acme.test/ # ui\n")
      write_lockfile('node_modules/left-pad' => private_package, 'node_modules/@acme/ui' =>
        public_package.merge('resolved' => 'https://ui.acme.test/@acme/ui/-/ui-1.0.0.tgz'))

      expect(status_and_offenses).to eq([0, []])
    end

    it 'passes a scoped package from the registry .npmrc sets for its scope' do
      write_files('.npmrc' => %(@acme:registry = "https://Npm.Acme.test:8443/api/npm/"\n))
      write_lockfile('node_modules/@acme/ui' =>
        public_package.merge('resolved' => 'https://npm.acme.test:8443/api/npm/@acme/ui/-/ui-1.0.0.tgz'))

      expect(status_and_offenses).to eq([0, []])
    end

    it 'reads a registry .npmrc takes from the environment' do
      ENV['UMARELL_SPEC_REGISTRY'] = 'https://npm.acme.test/'
      write_files('.npmrc' => "registry=${UMARELL_SPEC_REGISTRY}\n")
      write_lockfile('node_modules/left-pad' => private_package)

      expect(status_and_offenses).to eq([0, []])
    ensure
      ENV.delete('UMARELL_SPEC_REGISTRY')
    end

    it 'fails on a package from a host .npmrc does not set' do
      write_files('.npmrc' => <<~NPMRC)
        registry=https://npm.acme.test/
        # registry=https://evil.test/
        ; @x:registry=https://evil.test/
        //evil.test/:_authToken=abc123
        @unset:registry=${UMARELL_SPEC_UNSET}
        [extra]
        @y:registry=https://evil.test/
      NPMRC
      write_lockfile('node_modules/evil' => public_package.merge('resolved' => 'https://evil.test/evil-1.0.0.tgz'))
      status = nil

      expect { status = run_cli(request) }
        .to output(include('"rule":"foreign-host"').and(match(/\A(?!.*abc123)/m))).to_stdout
      expect(status).to eq(1)
      expect(status_and_rules).to eq([1, ['foreign-host']])
    end

    it 'fails on a package over HTTP from a registry .npmrc sets' do
      write_files('.npmrc' => "registry=http://npm.acme.test/\n")
      write_lockfile('node_modules/left-pad' =>
        public_package.merge('resolved' => 'http://npm.acme.test/left-pad/-/left-pad-1.3.0.tgz'))

      expect(status_and_rules).to eq([1, ['insecure-url']])
    end

    # Writes a lockfile as npm does, with the root entry before these
    def write_lockfile(packages)
      document = { 'name' => 'app', 'lockfileVersion' => 3, 'packages' => { '' => { 'name' => 'app' }, **packages } }
      write_files('package-lock.json' => JSON.pretty_generate(document))
    end

    def status_and_offenses
      status = nil
      offenses = document { status = run_cli(request) }.fetch('offenses')
      [status, offenses]
    end

    def status_and_rules
      status, offenses = status_and_offenses
      [status, offenses.map { |offense| offense.fetch('rule') }]
    end
  end

  context 'with the specs of the selected sources' do
    let(:request) { Umarell::Request.new(files: %w[lib/a.rb lib/b.rb], selection: :targets, only: ['specs']) }

    before { write_files('lib/a.rb' => '', 'lib/b.rb' => '', 'spec/a_spec.rb' => '') }

    it 'lists the selected sources without a spec, without failing' do
      status = nil

      expect(document { status = run_cli(request.with(format: :json)) }).to include(
        'tools' => [{ 'name' => 'specs', 'status' => 'advisory', 'seconds' => 0.0 }],
        'offenses' => [{ 'tool' => 'specs', 'file' => 'lib/b.rb', 'line' => nil, 'rule' => 'no-spec',
                         'message' => 'no spec file, expected spec/b_spec.rb' }]
      )
      expect(status).to eq(0)
    end

    it 'passes when every selected source has a spec' do
      expect { run_cli(request.with(files: ['lib/a.rb'])) }.to output(/^specs +passed/).to_stdout
      expect(offenses_of(request.with(files: ['lib/a.rb']))).to eq([])
    end

    it 'skips specs on a whole project' do
      expect { run_cli(Umarell::Request.new(only: ['specs'])) }
        .to output(/^specs +skipped  runs only on selected files$/).to_stdout
    end
  end

  context 'with the suppressions a change adds' do
    let(:request) { Umarell::Request.for('./', only: ['escapes'], selection: :changed) }

    before { init_repository }

    it 'lists a suppression comment the change adds and leaves out the ones the base has' do
      write_files('lib/a.rb' => <<~RUBY)
        class A
          def m # rubocop:disable Metrics/MethodLength
            1
          end
        end

        # The end
      RUBY
      commit_all
      File.write('lib/a.rb', "def n(a) # rubocop:disable Naming/MethodParameterName\nend\n", mode: 'a')
      status = nil

      expect { status = run_cli(request.with(files: ['lib/a.rb'])) }.to output(
        include("\nlib/a.rb:8: (rubocop) # rubocop:disable Naming/MethodParameterName\n" \
                "Suppressions added since main: 1, advisory\n", 'escapes: advisory')
      ).to_stdout
      expect(status).to eq(0)
    end

    it 'fails on an added suppression when .umarell.yml says so' do
      write_files('.umarell.yml' => "escapes:\n  advisory: false\n", 'a.rb' => "a = 1\n")
      commit_all
      write_files('a.rb' => "a = 1 # rubocop:disable Lint/UselessAssignment\n")
      failing = request.with(files: ['a.rb'])
      status = nil

      expect { status = run_cli(failing) }
        .to output(/^Suppressions added since main: 1\n.*^escapes  failed  0\.0s$/m).to_stdout
      expect(status).to eq(1)
      expect { run_cli(failing.with(format: :github)) }.to output(/^::error file=a\.rb,line=1/).to_stdout
      expect(document { run_cli(failing.with(format: :json)) }.fetch('tools'))
        .to eq([{ 'name' => 'escapes', 'status' => 'failed', 'seconds' => 0.0 }])
    end

    it 'leaves out a comment between two edits when the git configuration joins their hunks' do
      git('config', 'diff.interHunkContext', '5')
      write_files('a.rb' => "a = 1\n# :nocov:\nb = 1\n")
      commit_all
      write_files('a.rb' => "a = 2\n# :nocov:\nb = 2\n")

      expect { run_cli(request.with(files: ['a.rb'])) }.to output(/^escapes +passed/).to_stdout
    end

    it 'lists every comment that silences a tool in a new file' do
      commit_all
      write_files('new.txt' => <<~TEXT)
        a # rubocop:todo Metrics/AbcSize
        # :reek:NilCheck
        # caf\xE9
        # :nocov:
        # shellcheck disable=SC2086
        # hadolint global ignore=DL3008
        uses: a/b@v1 # zizmor: ignore[unpinned-uses]
        <%# erblint:disable SpaceInHtmlTag %>
        key = 'abc' # trufflehog:ignore
        # simplecov:disable branch
        // biome-ignore lint/suspicious/noDebugger: wanted
        <%# herb:disable html-tag-name-lowercase %>
        <%# herb:linter ignore %>
        <%# jscpd:ignore-start %>
      TEXT

      expect(offenses_of(request.with(files: ['new.txt'])).map { |offense| offense.values_at('line', 'rule') }).to eq(
        [[1, 'rubocop'], [2, 'reek'], [4, 'simplecov'], [5, 'shellcheck'], [6, 'hadolint'], [7, 'zizmor'],
         [8, 'erb_lint'], [9, 'trufflehog'], [10, 'simplecov'], [11, 'biome'], [12, 'herb'],
         [13, 'herb'], [14, 'jscpd']]
      )
    end

    it 'lists a biome-ignore only where a comment starts with it' do
      commit_all
      write_files('new.txt' => <<~TEXT)
        // biome-ignore lint/suspicious/noDebugger: wanted
        {/* biome-ignore lint/a11y/useAltText: decorative */}
        /*
         * biome-ignore lint/suspicious/noDebugger: wanted
        biome-ignore lint/suspicious/noDebugger: wanted
         */
        'biome' => /biome-ignore.*/
        // see biome-ignore in the documentation
      TEXT

      expect(offenses_of(request.with(files: ['new.txt'])).map { |offense| offense.values_at('line', 'rule') })
        .to eq([[1, 'biome'], [2, 'biome'], [4, 'biome'], [5, 'biome']])
    end

    it "lists jscpd's marker wherever jscpd obeys it" do
      commit_all
      write_files('new.txt' => <<~TEXT)
        /* jscpd:ignore-start */
        <!--jscpd:ignore-start-->
        <p title="jscpd:ignore-start"></p>
        /* jscpd:ignore-end */
        /* JSCPD:IGNORE-START */
        /* jscpd: ignore-start */
        // see jscpd:ignore in the documentation
      TEXT

      offenses = offenses_of(request.with(files: ['new.txt']))

      expect(offenses.map { |offense| offense.values_at('line', 'rule', 'message') }).to eq(
        [[1, 'jscpd', 'jscpd:ignore-start'], [2, 'jscpd', 'jscpd:ignore-start'], [3, 'jscpd', 'jscpd:ignore-start']]
      )
    end

    it 'reads a changed file that is not UTF-8' do
      write_files('a.rb' => "# caf\xE9\n")
      commit_all
      write_files('a.rb' => "# th\xE9\n# :nocov:\n")

      expect(offenses_of(request.with(files: ['a.rb'])))
        .to match([a_hash_including('line' => 2, 'rule' => 'simplecov')])
    end

    it 'lists the lines a change adds to an ignore file' do
      write_files('.rubocop_todo.yml' => "A:\n  Exclude:\n    - a.rb\n")
      commit_all
      File.write('.rubocop_todo.yml', "    - b.rb\n    - c.rb\n", mode: 'a')

      expect(offenses_of(request.with(files: ['.rubocop_todo.yml']))).to eq(
        [{ 'tool' => 'escapes', 'file' => '.rubocop_todo.yml', 'line' => 4, 'rule' => 'rubocop',
           'message' => 'lines added to the ignore file: 2' }]
      )
    end

    it 'reports lines added to config/bundler-audit.yml' do
      write_files('config/bundler-audit.yml' => "ignore:\n  - CVE-2020-0001\n")
      commit_all
      File.write('config/bundler-audit.yml', "  - CVE-2020-0002\n", mode: 'a')

      expect(offenses_of(request.with(files: ['config/bundler-audit.yml']))).to eq(
        [{ 'tool' => 'escapes', 'file' => 'config/bundler-audit.yml', 'line' => 3, 'rule' => 'bundler-audit',
           'message' => 'lines added to the ignore file: 1' }]
      )
    end

    it 'lists the lines a change adds to an ignore file whose diff .gitattributes turns off' do
      write_files('.gitattributes' => ".rubocop_todo.yml -diff\n",
                  '.rubocop_todo.yml' => "A:\n  Exclude:\n    - a.rb\n")
      commit_all
      File.write('.rubocop_todo.yml', "    - b.rb\n", mode: 'a')

      expect(offenses_of(request.with(files: ['.rubocop_todo.yml'])))
        .to match([a_hash_including('line' => 4, 'rule' => 'rubocop')])
    end

    it 'leaves out an ignore file that only lost lines' do
      write_files('.rubocop_todo.yml' => "A:\n  Exclude:\n    - a.rb\n    - b.rb\n")
      commit_all
      write_files('.rubocop_todo.yml' => "A:\n  Exclude:\n    - a.rb\n")

      expect { run_cli(request.with(files: ['.rubocop_todo.yml'])) }.to output(/^escapes +passed/).to_stdout
    end

    it 'leaves out the lines of a regenerated ignore file that silence nothing' do
      write_files('.rubocop_todo.yml' => <<~YAML, 'config/brakeman.ignore' => <<~JSON)
        # on 2026-01-01 00:00:00 UTC using RuboCop version 1.80.0.

        # Offense count: 2
        A:
          Exclude:
            - a.rb
            - b.rb
      YAML
        {
          "ignored_warnings": [
            {
              "fingerprint": "a"
            },
            {
              "fingerprint": "b"
            }
          ],
          "brakeman_version": "7.0.0"
        }
      JSON
      commit_all
      write_files('.rubocop_todo.yml' => <<~YAML, 'config/brakeman.ignore' => <<~JSON)
        # on 2026-02-01 00:00:00 UTC using RuboCop version 1.81.0.

        # Offense count: 1
        A:
          Exclude:
            - a.rb
      YAML
        {
          "ignored_warnings": [
            {
              "fingerprint": "a"
            }
          ],
          "brakeman_version": "7.1.0"
        }
      JSON

      expect(offenses_of(request.with(files: %w[.rubocop_todo.yml config/brakeman.ignore]))).to eq([])
    end

    it 'lists a Qlty limit that was raised or removed' do
      write_files('.umarell.yml' => <<~YAML)
        qlty:
          limits:
            smells: 10
            debt_minutes: 100
            complexity_per_1000_lines: 120.0
      YAML
      commit_all
      write_files('.umarell.yml' => "qlty:\n  limits:\n    smells: 12\n    complexity_per_1000_lines: 110.0\n")

      expect { run_cli(request.with(files: ['.umarell.yml'])) }.to output(
        include("\n.umarell.yml: (qlty) smells limit was 10, now 12\n" \
                ".umarell.yml: (qlty) debt_minutes limit was 100, now none\n" \
                "Suppressions added since main: 2, advisory\n")
      ).to_stdout
    end

    it 'lists the Qlty limits of a .umarell.yml the selection deleted' do
      write_files('.umarell.yml' => "qlty:\n  limits:\n    smells: 10\n", 'a.rb' => '')
      commit_all
      FileUtils.rm('.umarell.yml')
      removed = a_hash_including('file' => '.umarell.yml', 'message' => 'smells limit was 10, now none')

      expect(offenses_of(request.with(files: ['a.rb'], deleted: ['.umarell.yml']))).to match([removed])
      expect(offenses_of(request.with(files: [], deleted: ['.umarell.yml']))).to match([removed])
      expect(offenses_of(request.with(files: ['a.rb'], deleted: []))).to eq([])
    end

    it 'skips on a whole-project run' do
      expect { run_cli(Umarell::Request.new(only: ['escapes'])) }
        .to output(/^escapes +skipped  runs only on selected files$/).to_stdout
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
      FileUtils.touch('coverage/coverage.json')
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

      expect { status = run_cli(Umarell::Request.new, {}, tools) }.to output(/^coverage  passed  0\.0s\n\z/).to_stdout
      expect(status).to eq(0)
      expect(Umarell::Command).to have_received(:new).with(
        'undercover', ['--compare', `git rev-parse main`.chomp, '--simplecov', 'coverage/coverage.json', '--no-hint']
      )
    end

    it 'checks every change since the base when the subcommand gets no path' do
      stub_const('ARGV', ['coverage'])
      allow(Umarell::Command).to receive(:new) { command_returning(success) }

      expect { described_class.start }.to output(/^coverage  passed  0\.0s\n\z/).to_stdout
      expect(Umarell::Command).to have_received(:new).with('undercover', start_with('--compare'))
    end

    it 'fails with a message when there is no SimpleCov report' do
      FileUtils.rm('coverage/coverage.json')
      status = nil

      expect { status = run_cli(Umarell::Request.new, {}, tools) }
        .to output(%r{umarell: no coverage/coverage\.json: .*^coverage +failed}m).to_stdout
      expect(status).to eq(1)
      expect(Umarell::Command).not_to have_received(:new)
    end

    it 'fails when a changed source is newer than the report' do
      FileUtils.touch('coverage/coverage.json', mtime: Time.now - 60)
      status = nil

      expect { status = run_cli(Umarell::Request.new, {}, tools) }.to output(
        %r{umarell: coverage/coverage\.json is older than a\.rb: run the specs again\n.*^coverage +failed}m
      ).to_stdout
      expect(status).to eq(1)
      expect(Umarell::Command).not_to have_received(:new)
    end

    it 'reads the report .umarell.yml names' do
      write_files('.umarell.yml' => "coverage:\n  report: tmp/coverage.json\n", 'tmp/coverage.json' => '{}')
      FileUtils.rm('coverage/coverage.json')

      expect { run_cli(Umarell::Request.for('./'), {}, tools) }.to output(/^coverage +passed/).to_stdout
      expect(Umarell::Command).to have_received(:new).with(
        'undercover', ['--compare', `git rev-parse main`.chomp, '--simplecov', 'tmp/coverage.json', '--no-hint']
      )
    end

    it 'passes on a report older than a changed file that is not a source' do
      write_files('notes.md' => 'changed')
      FileUtils.touch('a.rb', mtime: Time.now - 120)
      FileUtils.touch('coverage/coverage.json', mtime: Time.now - 60)
      status = nil

      expect { status = run_cli(Umarell::Request.new, {}, tools) }.to output(/^coverage +passed/).to_stdout
      expect(status).to eq(0)
    end

    it 'looks only at the given paths' do
      FileUtils.touch('b.rb', mtime: Time.now - 120)
      FileUtils.touch('coverage/coverage.json', mtime: Time.now - 60)

      run_cli(Umarell::Request.new(files: ['b.rb'], selection: :targets), {}, tools)

      expect(Umarell::Command).to have_received(:new).with('undercover', include('--include-files', 'b.rb'))
    end

    it 'ignores a given path that is newer than the report but did not change' do
      FileUtils.touch('a.rb', mtime: Time.now - 120)
      FileUtils.touch('coverage/coverage.json', mtime: Time.now - 60)

      expect { run_cli(Umarell::Request.new(files: %w[a.rb b.rb], selection: :targets), {}, tools) }
        .to output(/^coverage +passed/).to_stdout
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
        .to output(/^coverage +skipped  no changed files$/).to_stdout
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
lib/tally.rb:3 revert 1-line hunk: SURVIVED\nMutants: 1, survived: 1, unproven: 0, advisory.*^mutations  advisory}m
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

    it 'tells the reporter how many changes it has tried' do
      progress = instance_double(Umarell::Progress, done: nil, note: nil)
      allow(progress).to receive(:above).and_yield
      allow(Umarell::Progress).to receive(:for).and_return(progress)

      expect { run_cli(Umarell::Request.new, {}, tools) }.to output.to_stdout

      expect(progress).to have_received(:note).with('mutations', '0 of 1 changes tried')
      expect(progress).to have_received(:note).with('mutations', '1 of 1 changes tried')
    end

    it 'passes when every mutant is killed' do
      expect { run_cli(Umarell::Request.new(verbose: true), { 'bundle' => noticing }, tools) }
        .to output(/hunk: killed\nMutants: 1, survived: 0, unproven: 0, advisory\n\n.*^mutations  passed/m).to_stdout
    end

    it 'prints only its summary line when every mutant is killed' do
      expect { run_cli(Umarell::Request.new, { 'bundle' => noticing }, tools) }
        .to output(/\A(?!.*hunk: killed).*^mutations  passed  0\.0s\n\z/m).to_stdout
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

    it 'skips when every change only deletes lines, and counts them' do
      write_files('lib/tally.rb' => "class Tally\n  def up\n  end\nend\n")

      expect { run_cli(Umarell::Request.new, {}, tools) }
        .to output(/^mutations  skipped  no change to undo, changes that only delete lines: 1$/).to_stdout
    end

    it 'skips when the change adds only comments' do
      write_files('lib/tally.rb' => "class Tally\n  # Counts\n  def up\n    1\n  end\nend\n")

      expect { run_cli(Umarell::Request.new, {}, tools) }
        .to output(/^mutations  skipped  no change to undo$/).to_stdout
    end

    it 'skips with no changed source file' do
      commit_all

      expect { run_cli(Umarell::Request.new, {}, tools) }
        .to output(/^mutations +skipped  no changed source files$/).to_stdout
    end

    it 'skips with no spec among the given paths' do
      expect { run_cli(Umarell::Request.new(files: ['lib/tally.rb'], selection: :targets), {}, tools) }
        .to output(/^mutations +skipped  no specs to run the mutants against$/).to_stdout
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
        .to output(/umarell: the specs fail before any mutation.*^mutations  failed/m).to_stdout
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

  context 'with the default number of mutation workers' do
    let(:tools) { Umarell::SUBCOMMANDS.fetch('mutations') }

    before do
      init_repository
      write_files('.gitignore' => "/tmp\n", 'spec/tally_spec.rb' => '', 'spec/lib/tally_spec.rb' => '')
      commit_all
      methods = Array.new(10) { |number| "  def m#{number}\n    #{number}\n  end\n" }
      write_files('lib/tally.rb' => "class Tally\n#{methods.join}end\n")
    end

    it 'runs half as many workers as the machine has cores' do
      expect(sandboxes_on(cores: 6)).to contain_exactly('1', '2', '3')
    end

    it 'runs no more than 8 workers' do
      expect(sandboxes_on(cores: 64)).to match_array(%w[1 2 3 4 5 6 7 8])
    end

    it 'runs one worker on a machine with one core' do
      expect(sandboxes_on(cores: 1)).to eq(['1'])
    end

    it 'runs one worker in a project with an app folder' do
      FileUtils.mkdir('app')

      expect(sandboxes_on(cores: 64)).to eq(['1'])
    end

    it 'runs the workers .umarell.yml names' do
      write_files('.umarell.yml' => "mutations:\n  workers: 1\n")

      expect(sandboxes_on(cores: 64)).to eq(['1'])
    end

    def sandboxes_on(cores:)
      allow(Etc).to receive(:nprocessors).and_return(cores)
      run_cli(Umarell::Request.for('./'), {}, tools)
      Dir.children('tmp/mutants')
    end
  end

  context 'with the mutations subcommand in a project with a test folder' do
    let(:tools) { Umarell::SUBCOMMANDS.fetch('mutations') }

    before do
      init_repository
      write_files('.gitignore' => "/tmp\n", 'lib/tally.rb' => "class Tally\n  def up\n    1\n  end\nend\n",
                  'test/tally_test.rb' => '', 'test/test_helper.rb' => '')
      commit_all
      write_files('lib/tally.rb' => "class Tally\n  def up\n    2\n  end\nend\n")
    end

    it 'runs minitest on the tests of the changed file' do
      status = nil

      expect { status = run_cli(Umarell::Request.new, {}, tools) }
        .to output(%r{Specs: test/tally_test.rb\n.*lib/tally.rb:3 revert 1-line hunk: SURVIVED}m).to_stdout
      expect(status).to eq(0)
      expect(Umarell::Command).to have_received(:new)
        .with('bundle', %w[exec minitest test/tally_test.rb], **in_a_sandbox).at_least(:once)
    end

    it 'runs bin/rails test with --fail-fast in a Rails application' do
      FileUtils.mkdir_p(%w[app/models test/models])
      FileUtils.mv('lib/tally.rb', 'app/models/tally.rb')
      FileUtils.mv('test/tally_test.rb', 'test/models/tally_test.rb')
      commit_all
      write_files('app/models/tally.rb' => "class Tally\n  def up\n    3\n  end\nend\n")

      run_cli(Umarell::Request.for('./'), {}, tools)

      expect(Umarell::Command).to have_received(:new)
        .with('bin/rails', %w[test --fail-fast test/models/tally_test.rb], **in_a_sandbox).at_least(:once)
    end

    def in_a_sandbox
      { environment: include('COVERAGE' => nil), chdir: include('/tmp/mutants/') }
    end
  end

  context 'with a project folder on disk' do
    it 'leaves vendored gems out of what the file tools analyze' do
      %w[lib vendor/bundle vendor/engines .github].each { |folder| FileUtils.mkdir_p(folder) }
      %w[app.rb index.html.erb README.md .rubocop.yml].each { |file| FileUtils.touch(file) }

      run_cli(Umarell::Request.for('./'))

      expect(Umarell::Command).to have_received(:new)
        .with('reek', contain_exactly('--force-exclusion', './lib', './vendor/engines',
                                      './app.rb', './index.html.erb', './README.md', './.rubocop.yml',
                                      './.reek.yml'))
      expect(Umarell::Command).to have_received(:new)
        .with('erb_lint', contain_exactly('--allow-no-files', './lib', './vendor/engines',
                                          './index.html.erb'))
      expect(Umarell::Command).to have_received(:new)
        .with('rubocop', contain_exactly('--force-exclusion', '--only-recognized-file-types', './lib',
                                         './vendor/engines', './app.rb', './index.html.erb', './README.md',
                                         './.rubocop.yml', './.reek.yml'))
      expect(Umarell::Command).to have_received(:new).with('bundler-audit', %w[check --update ./])
    end

    it 'leaves the copies of umarell mutations out of what the file tools analyze' do
      %w[lib tmp/mutants/1/lib tmp/cache].each { |folder| FileUtils.mkdir_p(folder) }
      FileUtils.touch('app.rb')

      run_cli(Umarell::Request.for('./'))

      expect(Umarell::Command).to have_received(:new)
        .with('reek', contain_exactly('--force-exclusion', './lib', './tmp/cache', './app.rb', './.rubocop.yml',
                                      './.reek.yml'))
    end

    it 'keeps -w2 when config/brakeman.yml sets something else' do
      write_files('config/brakeman.yml' => ":output_files:\n  - tmp/brakeman.html\n")

      run_cli(Umarell::Request.new(rails: true))

      expect(Umarell::Command).to have_received(:new)
        .with('brakeman', %w[-q --no-pager --no-summary -o /dev/stdout -w2 ./])
    end

    it 'adds the arguments .umarell.yml gives a tool to its command' do
      FileUtils.mkdir('app')
      write_files('.umarell.yml' => "brakeman:\n  arguments: ['--ensure-latest']\n")

      run_cli(Umarell::Request.for('./'))

      expect(Umarell::Command).to have_received(:new)
        .with('brakeman', %w[-q --no-pager --no-summary -o /dev/stdout --ensure-latest -w2 ./])
    end

    it "keeps an argument of .umarell.yml that can take a value away from brakeman's path" do
      write_files('.umarell.yml' => "brakeman:\n  arguments: ['--ensure-latest']\n",
                  'app/a.rb' => '', 'config/brakeman.yml' => ":min_confidence: 1\n")

      run_cli(Umarell::Request.for('./'))

      expect(Umarell::Command).to have_received(:new)
        .with('brakeman', %w[-q --no-pager --no-summary -o /dev/stdout --ensure-latest -q ./])
    end

    it 'leaves the vendored gems out of a glob that reaches them' do
      vendor_gems_and_set_glob('{app,vendor}/**/*.erb')

      run_cli(Umarell::Request.for('./'))

      expect(Umarell::Command).to have_received(:new)
        .with('erb_lint', ['--allow-no-files', 'app/views/a.html.erb', 'app/views/a.text.erb',
                           'vendor/engines/e/e.html.erb'])
    end

    it 'hands erb_lint the folders when the glob starts with **/' do
      vendor_gems_and_set_glob('**/*.{html,text}{+*,}.erb')
      FileUtils.touch('notes.text.erb')

      run_cli(Umarell::Request.for('./'))

      expect(Umarell::Command).to have_received(:new)
        .with('erb_lint', contain_exactly('--allow-no-files', './app', './lib', './vendor/engines',
                                          './index.html.erb', './notes.text.erb'))
    end

    it 'skips erb_lint when a folder glob names no file' do
      vendor_gems_and_set_glob('app/assets/**/*.erb')

      expect { run_cli(Umarell::Request.for('./')) }
        .to output(/^erb_lint +skipped  no supported files$/).to_stdout
    end

    it 'has erb_lint cache a whole-project run when .umarell.yml asks for it' do
      write_files('.umarell.yml' => "erb_lint:\n  cache: true\n")

      expect(erb_lint_arguments[2..3]).to match(['--cache-dir', %r{/caches/umarell/erb_lint/\h{64}\z}])
      expect(erb_lint_arguments(files: ['a.html.erb'], selection: :modified)).not_to include('--cache')
      expect(erb_lint_arguments(autofix: true)).not_to include('--cache')
    end

    it "moves erb_lint's cache when a file its RuboCop config inherits changes" do
      write_files('.umarell.yml' => "erb_lint:\n  cache: true\n", '.rubocop.yml' => "inherit_from: .rubocop_todo.yml\n",
                  '.rubocop_todo.yml' => '', '.erb_lint.yml' => <<~YAML)
                    linters:
                      Rubocop:
                        enabled: true
                        rubocop_config:
                          inherit_from:
                            - .rubocop.yml
                  YAML

      expect { write_files('.rubocop_todo.yml' => "Style/StringLiterals:\n  Enabled: false\n") }
        .to(change { erb_lint_arguments[3] })
    end

    it "moves erb_lint's cache when its arguments in .umarell.yml change" do
      write_files('.umarell.yml' => "erb_lint:\n  cache: true\n")
      folder = erb_lint_arguments.last(2).first
      write_files('.umarell.yml' => "erb_lint:\n  cache: true\n  arguments: ['--disable-inline-configs']\n")

      expect(erb_lint_arguments).to match(
        ['--allow-no-files', '--disable-inline-configs', '--cache', '--cache-dir',
         satisfy { |path| path.include?('/umarell/erb_lint/') && path != folder }, './']
      )
    end

    it 'runs erb_lint without its cache when the cache folder cannot be written' do
      write_files('.umarell.yml' => "erb_lint:\n  cache: true\n", 'caches' => '')

      expect(erb_lint_arguments).to eq(['--allow-no-files', './'])
    end

    def erb_lint_arguments(**request)
      arguments = nil
      run_cli(Umarell::Request.for('./', **request))
      expect(Umarell::Command).to have_received(:new).at_least(:once)
                                                     .with('erb_lint', satisfy { |list| arguments = list })
      arguments
    end

    def vendor_gems_and_set_glob(glob)
      %w[vendor/bundle/gems/g/app/views/v.html.erb app/views/a.html.erb app/views/a.text.erb lib/b.html.erb
         vendor/engines/e/e.html.erb index.html.erb].each { |path| write_files(path => '') }
      write_files('.erb_lint.yml' => "glob: \"#{glob}\"\n")
    end

    it 'points bundler-audit at the config Rails generates' do
      write_files('config/bundler-audit.yml' => "ignore:\n")

      run_cli(Umarell::Request.new)

      expect(Umarell::Command).to have_received(:new)
        .with('bundler-audit', %w[check --update --config config/bundler-audit.yml ./])
    end

    it "keeps bundler-audit's own file when the project has both" do
      write_files('config/bundler-audit.yml' => "ignore:\n", '.bundler-audit.yml' => "ignore:\n")

      run_cli(Umarell::Request.new)

      expect(Umarell::Command).to have_received(:new).with('bundler-audit', %w[check --update ./])
    end

    it "runs reek with umarell's config outside Rails when the project has none" do
      FileUtils.rm('.reek.yml')

      run_cli(Umarell::Request.new)

      expect(Umarell::Command).to have_received(:new)
        .with('reek', ['--force-exclusion', '--config', end_with('/config/ruby/reek.yml'), './'])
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

  # The offenses of a JSON run
  def offenses_of(request)
    document { run_cli(request.with(format: :json)) }.fetch('offenses')
  end

  def fixture(name)
    File.read(File.expand_path("../fixtures/#{name}", __dir__))
  end

  # Runs the CLI with every command replaced by a double; results maps a command name to what it returns, or to
  # a callable that gets the command's arguments and options
  def run_cli(request, results = {}, tools = Umarell::TOOLS)
    allow(Umarell::Command).to receive(:new) do |name, *arguments, **options|
      command_returning(results.fetch(name, success), *arguments, options)
    end
    described_class.new(tools, instance_double(Umarell::Arguments, parse: request)).run
  end

  # Puts an executable of that name where npm installs the project's own
  def install_locally(name)
    write_files("node_modules/.bin/#{name}" => '')
    FileUtils.chmod('+x', "node_modules/.bin/#{name}")
  end

  def command_returning(result, *call)
    command = instance_double(Umarell::Command)
    allow(command).to receive(:run) { result.is_a?(Proc) ? result.call(*call) : result }
    command
  end
end
