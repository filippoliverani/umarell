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

    expect(arguments.parse).to eq(Umarell::Request.new(project: './', files: ['a.rb'], rails: true, autofix: false))
  end

  it 'exits with an error if option not supported' do
    ARGV.replace(['-unsupported_option'])

    expect { arguments.parse }
      .to output(/invalid option/).to_stderr
      .and raise_error(SystemExit) { |error| expect(error.status).to eq(1) }
  end

  it 'exits with an error if an option gets an unexpected value' do
    ARGV.replace(['--autofix=yes'])

    expect { arguments.parse }
      .to output(/needless argument/).to_stderr
      .and raise_error(SystemExit) { |error| expect(error.status).to eq(1) }
  end

  it 'rejects an unknown format' do
    ARGV.replace(['--format', 'xml'])

    expect { arguments.parse }
      .to output(/invalid argument/).to_stderr
      .and raise_error(SystemExit) { |error| expect(error.status).to eq(1) }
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

      expect(arguments.parse.files).to contain_exactly('app/modified.rb', 'app/with space.rb')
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

      expect(arguments.parse).to eq(Umarell::Request.new(project: './', files: [], rails: true, modified: true))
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

    def commit_files(*paths)
      paths.each do |path|
        FileUtils.mkdir_p(File.dirname(path))
        File.write(path, 'original')
      end
      commit_all
    end

    def commit_all
      git('init', '--quiet')
      git('add', '.')
      git('-c', 'user.name=Umarell', '-c', 'user.email=umarell@example.com',
          '-c', 'commit.gpgsign=false', 'commit', '--quiet', '--message', 'Initial commit')
    end

    def git(*arguments)
      system('git', *arguments, exception: true)
    end
  end
end
