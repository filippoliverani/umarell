# frozen_string_literal: true

require 'tmpdir'

describe Umarell::Arguments do
  subject(:arguments) { described_class.new }

  around do |example|
    Dir.mktmpdir { |dir| Dir.chdir(dir) { example.run } }
  end

  it 'uses default target if not present' do
    ARGV.replace([])

    expect(arguments.parse).to eq(Umarell::Request.new(project: './', files: [], rails: false, autofix: false))
  end

  it 'detects a Rails application by its app folder' do
    FileUtils.mkdir_p('an_app/app')
    ARGV.replace(['-a', 'an_app'])

    expect(arguments.parse).to eq(Umarell::Request.new(project: 'an_app', files: [], rails: true, autofix: true))
  end

  it 'selects a file target and keeps the project at the current directory' do
    FileUtils.mkdir_p('app')
    FileUtils.touch('a.rb')
    ARGV.replace(['a.rb'])

    expect(arguments.parse).to eq(Umarell::Request.new(files: ['a.rb'], selection: :targets, rails: true))
  end

  it 'selects several files and the files under several folders' do
    write_files('a.rb' => '', 'b.rb' => '', 'app/models/c.rb' => '', 'lib/d.rb' => '')
    ARGV.replace(['a.rb', 'app', 'lib'])

    expect(arguments.parse).to eq(
      Umarell::Request.new(project: './', files: ['a.rb', 'app/models/c.rb', 'lib/d.rb'], selection: :targets,
                           rails: true)
    )
  end

  it 'exits with an error when its only target does not exist' do
    ARGV.replace(['nope'])

    expect { arguments.parse }.to abort_with(/no such file or directory: nope$/)
  end

  it 'names every target that does not exist' do
    FileUtils.touch('a.rb')
    ARGV.replace(['nope', 'a.rb', 'neither'])

    expect { arguments.parse }.to abort_with(/no such file or directory: nope neither$/)
  end

  it 'exits with an error if option not supported' do
    ARGV.replace(['-unsupported_option'])

    expect { arguments.parse }
      .to output(/invalid option/).to_stderr
      .and raise_error(SystemExit) { |error| expect(error.status).to eq(1) }
  end

  it 'names the closest option to a mistyped one' do
    ARGV.replace(['--frmat=json'])

    expect { arguments.parse }
      .to abort_with("umarell: invalid option: --frmat (did you mean --format?), see 'umarell --help'\n")
  end

  it 'exits with an error if an option gets an unexpected value' do
    ARGV.replace(['--autofix=yes'])

    expect { arguments.parse }
      .to output(/needless argument/).to_stderr
      .and raise_error(SystemExit) { |error| expect(error.status).to eq(1) }
  end

  it 'accepts --format github' do
    ARGV.replace(['--format', 'github'])

    expect(arguments.parse.format).to eq(:github)
  end

  it 'accepts --format compact' do
    ARGV.replace(['--format', 'compact'])

    expect(arguments.parse.format).to eq(:compact)
  end

  it 'names the valid formats for an unknown one' do
    ARGV.replace(['--format', 'xml'])

    expect { arguments.parse }.to abort_with(
      'umarell: invalid argument: --format xml (use text, json, github or compact), ' \
      "see 'umarell --help'\n"
    )
  end

  it 'prints the version and exits' do
    ARGV.replace(['-v'])

    expect { arguments.parse }
      .to output("umarell: #{Umarell::VERSION}\n").to_stdout
      .and raise_error(SystemExit) { |error| expect(error.status).to eq(0) }
  end

  it 'parses autofix option' do
    ARGV.replace(['-a'])

    expect(arguments.parse.autofix?).to be(true)
  end

  it 'parses the names of the tools to run' do
    ARGV.replace(['--only', 'rubocop,reek'])

    expect(arguments.parse.only).to eq(%w[rubocop reek])
  end

  it 'disables autofix by default' do
    ARGV.replace([])

    expect(arguments.parse.autofix?).to be(false)
  end

  context 'with modified option' do
    it 'targets modified and untracked files under the target' do
      commit_files('app/committed.rb', 'app/deleted.rb', 'app/modified.rb', 'outside.rb')
      File.write('app/modified.rb', 'changed')
      File.write('app/with space.rb', 'new')
      File.write('outside.rb', 'changed')
      File.delete('app/deleted.rb')
      ARGV.replace(['-m', 'app'])

      expect(arguments.parse).to have_attributes(
        files: contain_exactly('app/modified.rb', 'app/with space.rb'), deleted: ['app/deleted.rb']
      )
    end

    it 'targets files whose changes are staged' do
      commit_files('app/staged.rb')
      File.write('app/staged.rb', 'changed')
      File.write('app/added.rb', 'new')
      git('add', '.')
      ARGV.replace(['-m'])

      expect(arguments.parse.files).to contain_exactly('app/staged.rb', 'app/added.rb')
    end

    it 'selects no files when nothing is modified' do
      commit_files('app/committed.rb')
      ARGV.replace(['-m'])

      expect(arguments.parse).to eq(Umarell::Request.new(project: './', files: [], rails: true, selection: :modified))
    end

    it 'leaves vendored gems out' do
      git('init', '--quiet')
      git('config', 'core.excludesFile', File::NULL)
      %w[lib vendor/bundle/ruby].each do |folder|
        FileUtils.mkdir_p(folder)
        FileUtils.touch("#{folder}/a.rb")
      end
      ARGV.replace(['-m'])

      expect(arguments.parse.files).to eq(['lib/a.rb'])
    end

    it 'exits with an error outside a git repository' do
      ARGV.replace(['-m'])

      expect { arguments.parse }
        .to output(/not a git repository.*cannot list modified files/m).to_stderr_from_any_process
        .and raise_error(SystemExit) { |error| expect(error.status).to eq(1) }
    end

    it 'narrows modified files to several targets' do
      commit_files('app/a.rb', 'lib/b.rb', 'outside.rb')
      write_files('app/a.rb' => 'changed', 'lib/b.rb' => 'changed', 'outside.rb' => 'changed')
      ARGV.replace(['-m', 'app', 'lib'])

      expect(arguments.parse.files).to contain_exactly('app/a.rb', 'lib/b.rb')
    end

    it 'exits with an error when a target does not exist' do
      commit_files('a.rb')
      ARGV.replace(['-m', 'nope'])

      expect { arguments.parse }.to abort_with(/no such file or directory: nope$/)
    end
  end

  context 'with changed option' do
    it 'selects the files changed since the base, committed, uncommitted and untracked' do
      commit_files('a.rb', 'b.rb', 'c.rb')
      git('switch', '--quiet', '--create', 'topic')
      write_files('b.rb' => 'committed')
      commit_all
      write_files('c.rb' => 'uncommitted', 'd.rb' => 'untracked')
      ARGV.replace(['--changed'])

      expect(arguments.parse).to eq(
        Umarell::Request.new(project: './', files: %w[b.rb c.rb d.rb], selection: :changed)
      )
    end

    it 'narrows changed files to a target' do
      commit_files('app/a.rb', 'app/deleted.rb', 'deleted.rb', 'outside.rb')
      write_files('app/a.rb' => 'changed', 'outside.rb' => 'changed')
      FileUtils.rm(['app/deleted.rb', 'deleted.rb'])
      ARGV.replace(['-c', 'app'])

      expect(arguments.parse).to have_attributes(files: ['app/a.rb'], deleted: ['app/deleted.rb'])
    end

    it 'exits with an error outside a git repository' do
      ARGV.replace(['--changed'])

      expect { arguments.parse }.to abort_with(/not a git repository/)
    end

    it 'exits with an error when -m is also given' do
      commit_files('a.rb')
      ARGV.replace(['-m', '--changed'])

      expect { arguments.parse }.to abort_with(/-m and --changed cannot be used together/)
    end

    it 'rejects -q with --verbose' do
      ARGV.replace(['-q', '--verbose'])

      expect { arguments.parse }.to abort_with(/-q and --verbose cannot be used together/)
    end

    it 'asks about a --base nothing changed since' do
      commit_files('a.rb')
      git('switch', '--quiet', '--create', 'topic')
      ARGV.replace(['--changed', '--base', 'main'])
      request = nil

      expect { request = arguments.parse }
        .to output("umarell: nothing changed since main: is it the branch this one started from?\n").to_stderr
      expect(request).to eq(Umarell::Request.new(files: [], selection: :changed, base: 'main'))
    end

    it 'says nothing when something changed since --base' do
      commit_files('a.rb')
      git('switch', '--quiet', '--create', 'topic')
      write_files('b.rb' => 'committed')
      commit_all
      ARGV.replace(['--changed', '--base', 'main'])

      expect { arguments.parse }.not_to output.to_stderr
    end

    it 'says nothing when something changed since --base outside the target folder' do
      commit_files('engines/a/a.rb', 'engines/b/b.rb')
      git('switch', '--quiet', '--create', 'topic')
      write_files('engines/b/b.rb' => 'changed')
      ARGV.replace(['--base', 'main', 'engines/a'])

      expect { arguments.parse }.not_to output.to_stderr
    end

    it 'goes on when git cannot compare with --base' do
      commit_files('a.rb')
      git('switch', '--quiet', '--orphan', 'unrelated')
      commit_all
      ARGV.replace(['--base', 'main'])

      expect { arguments.parse }.not_to output.to_stderr
    end

    it 'says nothing without --base' do
      commit_files('a.rb')
      ARGV.replace(['--changed'])

      expect { arguments.parse }.not_to output.to_stderr
    end

    it 'exits with an error when git does not know the --base ref, with or without --changed' do
      commit_files('a.rb')

      [%w[--base origin/gone], %w[--changed --base origin/gone]].each do |argv|
        ARGV.replace(argv)
        expect { described_class.new.parse }.to abort_with(%r{--base origin/gone is not a commit git knows})
      end
    end
  end

  context 'with a subcommand' do
    subject(:arguments) { Umarell::SubcommandArguments.new('coverage', 'A summary') }

    it 'accepts --base, --format, --quiet and paths' do
      commit_files('a.rb', 'lib/b.rb')
      ARGV.replace(['--base', 'main', '--format', 'json', '-q', './a.rb', 'lib'])

      expect(arguments.parse).to eq(
        Umarell::Request.new(files: ['a.rb', 'lib/b.rb'], selection: :targets, base: 'main', format: :json, quiet: true)
      )
    end

    it 'asks about a --base nothing changed since' do
      commit_files('a.rb')
      ARGV.replace(['--base', 'main'])

      expect { arguments.parse }
        .to output("umarell: nothing changed since main: is it the branch this one started from?\n").to_stderr
    end

    it 'accepts --verbose' do
      commit_files('a.rb')
      ARGV.replace(['--verbose'])

      expect(arguments.parse.verbose).to be(true)
    end

    it 'rejects --autofix' do
      ARGV.replace(['--autofix'])

      expect { arguments.parse }.to abort_with(/invalid option: --autofix/)
    end

    it 'exits with an error outside a git repository' do
      ARGV.replace([])

      expect { arguments.parse }.to abort_with(/not a git repository/)
    end
  end

  def commit_files(*paths)
    init_repository
    write_files(paths.to_h { |path| [path, 'original'] })
    commit_all
  end
end
