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

    it 'checks minitest tests with rubocop-minitest where the project has no RuboCop config' do
      write_files('test/tally_test.rb' => <<~RUBY)
        class TallyTest < Minitest::Test
          def test_add_zero
            assert_equal nil, Tally.new.add(0)
          end
        end
      RUBY

      expect(rubocop_offenses).to include(['test/tally_test.rb', 'Minitest/AssertNil'])
      FileUtils.mkdir('app')
      expect(rubocop_offenses).to include(['test/tally_test.rb', 'Minitest/AssertNil'])
    end

    it 'does not ask a Rails application for class comments' do
      write_files('app/models/post.rb' => "class Post\n  def run\n    go\n  rescue => e\n    puts e\n  end\nend\n")

      expect(rubocop_offenses).to include(['app/models/post.rb', 'Naming/RescuedExceptionsVariableName'])
      expect(rubocop_offenses.map(&:last)).not_to include('Style/Documentation')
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

      output, = Open3.capture2e(environment.merge('LC_ALL' => 'C'), RbConfig.ruby, executable, '-m',
                                '--only', 'rubocop')

      expect(output.force_encoding(Encoding::UTF_8)).to include('é.rb:3:1: C: [Correctable] Style/RescueStandardError')
    end

    it 'gives reek a Rails configuration when the project has none' do
      FileUtils.mkdir_p('vendor/bundle')
      write_files('app/controllers/posts_controller.rb' => <<~RUBY)
        class PostsController
          def show
            @post
          end

          def label(short)
            short ? 'a' : 'b'
          end
        end
      RUBY
      write_files('db/migrate/1_create_posts.rb' => <<~RUBY)
        class CreatePosts
          def change(short)
            short ? 'a' : 'b'
          end
        end
      RUBY

      expect(offenses('--only', 'reek')).to eq([['./app/controllers/posts_controller.rb', 'ControlParameter']])
    end

    it 'lets reek accept the name RuboCop wants for a rescued exception' do
      File.write('a.rb', <<~RUBY)
        # A thing
        class Thing
          def run(list)
            list.each(&:go)
          rescue StandardError => e
            warn e
            x = list
            x
          end
        end
      RUBY

      expect(offenses('--only', 'reek')).to eq([['a.rb', 'UncommunicativeVariableName']])
      FileUtils.mkdir('app')
      expect(offenses('--only', 'reek')).to eq([['a.rb', 'UncommunicativeVariableName']])
    end

    def rubocop_offenses(extra = {})
      offenses('-m', '--only', 'rubocop', extra:)
    end

    def offenses(*options, extra: {})
      stdout, = Open3.capture3(environment.merge(extra), RbConfig.ruby, executable, *options, '--format', 'json')
      JSON.parse(stdout.force_encoding(Encoding::UTF_8)).fetch('offenses')
          .map { |offense| offense.values_at('file', 'rule') }
    end
  end

  context 'with a minitest project' do
    around do |example|
      Dir.mktmpdir { |dir| Dir.chdir(dir) { example.run } }
    end

    it 'records a minitest run for umarell mutations' do
      init_repository
      write_files('.gitignore' => "/coverage\n", 'lib/tally.rb' => "class Tally\n  def up\n    1\n  end\nend\n",
                  'test/tally_test.rb' => <<~RUBY)
                    require 'simplecov'
                    SimpleCov.start
                    require 'minitest/autorun'
                    require 'umarell/minitest'
                    require 'tally'

                    class TallyTest < Minitest::Test
                      def test_up
                        assert_equal 1, Tally.new.up
                      end
                    end
                  RUBY
      commit_all

      expect(recorded_run).to include('spec_files' => ['test/tally_test.rb'], 'passed' => true)
      expect(recorded_run('-i', '/nothing/')).to include('passed' => false)
    end

    def recorded_run(*options)
      library = File.expand_path('../../lib', __dir__)
      output, = Open3.capture2e(RbConfig.ruby, '-Ilib', "-I#{library}", 'test/tally_test.rb', *options)
      records = Dir.glob('coverage/spec_runs/*.json')
      expect(records.size).to eq(1), output
      JSON.parse(File.read(records.first))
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
      expect(output).to match(/rubocop: failed in \d+\.\ds\nnoise\n/)
        .and match(/1 failed, 4 passed, 15 skipped in \d+\.\ds\n\z/)
    end

    it 'lists the tools and the subcommands in its help' do
      output, = Open3.capture2e(environment, RbConfig.ruby, executable, '--help')

      expect(output).to include("Tools:\n    bundler-audit, brakeman, rubocop, erb_lint, reek, trufflehog\n",
                                "    umarell coverage     Fail when no spec ran a changed line\n")
    end

    it 'says what a subcommand does in its help' do
      output, = Open3.capture2e(environment, RbConfig.ruby, executable, 'mutations', '-h')

      expect(output)
        .to start_with("Usage: umarell mutations [options] [path ...]\n\nList the changes no spec notices\n")
    end

    it 'exits 0 when every tool passes' do
      stub_tools('exit 0')

      _output, status = Open3.capture2e(environment, RbConfig.ruby, executable)

      expect(status).to be_success
    end

    it 'prints no colour codes into a pipe' do
      stub_tools('exit 0')

      output, = Open3.capture2e(environment, RbConfig.ruby, executable)

      expect(output).to match(/^rubocop +passed/)
      expect(output).not_to include("\e[")
    end

    it 'prints nothing but the summary for passing tools' do
      stub_tools('echo noise')

      output, = Open3.capture2e(environment, RbConfig.ruby, executable)

      expect(output).not_to include('noise')
      expect(output).to match(/^rubocop +passed/)
    end

    it 'prints JSON and exits 1 with --format json' do
      stub_tools('exit 0', 'rubocop' => '/bin/cat "$UMARELL_FIXTURE"; exit 1')
      fixture = File.expand_path('../fixtures/rubocop.json', __dir__)

      stdout, _stderr, status = Open3.capture3(environment.merge('UMARELL_FIXTURE' => fixture),
                                               RbConfig.ruby, executable, '--format', 'json')

      expect(status.exitstatus).to eq(1)
      expect(JSON.parse(stdout).fetch('offenses').first.fetch('rule')).to eq('Style/FrozenStringLiteralComment')
    end

    it 'treats coverage as a subcommand and ./coverage as a target' do
      stub_tools('echo analyzed "$@"', 'undercover' => 'echo checked')
      File.symlink(`which git`.chomp, File.join(bin, 'git'))
      commit_a_change_with_coverage

      subcommand, = Open3.capture2e(environment, RbConfig.ruby, executable, 'coverage', '--verbose')
      target, = Open3.capture2e(environment, RbConfig.ruby, executable, './coverage', '--verbose')

      expect(subcommand).to include("checked\n").and match(/^coverage  passed  \d+\.\ds\n\z/)
      expect(target).to match(%r{analyzed .*\./coverage$})
    end

    it 'reads a jscpd configuration and report that are not ASCII in the C locale' do
      stub_tools('exit 0', 'jscpd' => <<~SH)
        [ "$1" = --version ] && echo 'jscpd 5.5.0' && exit
        while [ "$1" != --output ]; do shift; done
        /bin/cat report.json > "$2/jscpd-report.json"
      SH
      File.symlink(`which git`.chomp, File.join(bin, 'git'))
      copy_a_template_whose_name_is_not_ascii

      output, = Open3.capture2e(environment.merge('LC_ALL' => 'C'), RbConfig.ruby, executable, '-m',
                                '--only', 'jscpd')

      expect(output.force_encoding(Encoding::UTF_8)).to include("è.erb:1: (exact) 15 lines repeated in a.erb:1\n")
    end

    # A repository whose working tree changes one file and holds a SimpleCov report
    def commit_a_change_with_coverage
      init_repository
      write_files('a.rb' => '', 'coverage/coverage.json' => '{}')
      commit_all
      write_files('a.rb' => 'changed')
      FileUtils.touch('coverage/coverage.json')
    end

    # A repository with a new template, a jscpd configuration and the report the stub hands over
    def copy_a_template_whose_name_is_not_ascii
      init_repository
      clone = { firstFile: { name: 'a.erb', start: 1 }, secondFile: { name: 'è.erb', start: 1 },
                kind: 'exact', lines: 15 }
      write_files('a.erb' => 'card', '.jscpd.json' => '{"ignore": ["città/**"]}',
                  'report.json' => JSON.generate(duplicates: [clone]))
      commit_all
      write_files('è.erb' => 'card')
    end

    # Makes the current directory a Rails application with a shell script standing in for each tool
    def stub_tools(default, scripts = {})
      FileUtils.mkdir_p(['app', bin])
      [*Umarell::TOOLS.map(&:name), *scripts.keys].each do |name|
        File.write(File.join(bin, name), "#!/bin/sh\n#{scripts.fetch(name, default)}\n", perm: 0o755)
      end
    end
  end
end
