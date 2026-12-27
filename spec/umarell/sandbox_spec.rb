# frozen_string_literal: true

require 'tmpdir'

describe Umarell::Sandbox do
  let(:settings) { Umarell::MutationSettings.new(copy: ['.env*', '.bundle/config', 'builds/**/*']) }
  let(:sandbox) { described_class.all(settings).first }

  around do |example|
    Dir.mktmpdir do |dir|
      Dir.chdir(dir) do
        init_repository
        write_files('.gitignore' => "/log/*\n/tmp/*\n/vendor/bundle\n/node_modules\n.env*\n/.bundle\n/builds/*\n",
                    'app/price.rb' => "price\n", 'bin/rspec' => "rspec\n", 'vendor/javascript/swiper.js' => '')
        File.chmod(0o755, 'bin/rspec')
        commit_all
        example.run
      end
    end
  end

  it 'builds one sandbox per worker' do
    sandboxes = described_class.all(Umarell::MutationSettings.new(workers: 2), root: '/repo')

    expect(sandboxes.map(&:path)).to eq(%w[/repo/tmp/mutants/1 /repo/tmp/mutants/2])
    expect(sandboxes.map { |sandbox| sandbox.env.fetch('TEST_ENV_NUMBER') }).to eq(['', '2'])
    expect(sandboxes.map(&:env)).to all(include('COVERAGE' => nil, 'SPEC_OPTS' => nil))
  end

  it "adds the settings' variables to the environment" do
    sandbox = described_class.all(Umarell::MutationSettings.new(env: { 'JS_RETRY_COUNT' => 1 })).first

    expect(sandbox.env).to include('JS_RETRY_COUNT' => '1', 'TEST_ENV_NUMBER' => '')
  end

  describe '#sync' do
    it 'copies the tracked and untracked files with their modes, plus the ignored files the settings name' do
      write_files('app/draft.rb' => '', '.env.test' => '', '.bundle/config' => '', 'builds/application.js' => '',
                  'log/test.log' => '')

      sandbox.sync

      expect(files_in_sandbox).to eq(%w[.bundle/config .env.test .gitignore app/draft.rb app/price.rb bin/rspec
                                        builds/application.js vendor/javascript/swiper.js])
      expect(File).to be_executable('tmp/mutants/1/bin/rspec')
    end

    it 'links the folders the settings name' do
      write_files('vendor/bundle/a_gem.rb' => "a gem\n")
      sandbox = described_class.all(Umarell::MutationSettings.new(link: ['vendor/bundle'])).first

      2.times { sandbox.sync }

      expect(File.readlink('tmp/mutants/1/vendor/bundle')).to eq(File.join(Dir.pwd, 'vendor/bundle'))
      expect(File.read('tmp/mutants/1/vendor/bundle/a_gem.rb')).to eq("a gem\n")
      expect(File).to exist('tmp/mutants/1/vendor/javascript/swiper.js')
    end

    it 'links a linked folder of the project to its copy' do
      File.symlink('app', 'engine')

      2.times { sandbox.sync }
      sandbox.mutate('app/price.rb', "mutant\n")

      expect(File.read('tmp/mutants/1/engine/price.rb')).to eq("mutant\n")
      expect(File.read('engine/price.rb')).to eq("price\n")
    end

    it 'leaves out a link to a folder outside the project' do
      Dir.mktmpdir do |outside|
        File.symlink(outside, 'shared')

        sandbox.sync

        expect(File).not_to be_symlink('tmp/mutants/1/shared')
        expect(File).to exist('tmp/mutants/1/app/price.rb')
      end
    end

    it 'replaces a sandbox file with the linked folder that took its place in the checkout' do
      write_files('engine' => '')
      sandbox.sync
      FileUtils.rm('engine')
      File.symlink('app', 'engine')

      sandbox.sync

      expect(File.read('tmp/mutants/1/engine/price.rb')).to eq("price\n")
    end

    it 'leaves earlier sandboxes out of a sandbox when tmp is not ignored' do
      File.write('.gitignore', '')

      2.times { sandbox.sync }

      expect(files_in_sandbox).to eq(%w[.gitignore app/price.rb bin/rspec vendor/javascript/swiper.js])
    end

    it 'carries the .git file of a linked worktree so the copy resolves the same test databases' do
      git('worktree', 'add', '--quiet', 'linked', '-b', 'linked')

      described_class.all(settings, root: File.join(Dir.pwd, 'linked')).first.sync

      expect(File.read('linked/tmp/mutants/1/.git')).to eq(File.read('linked/.git'))
      expect(File).to exist('linked/tmp/mutants/1/app/price.rb')
    end

    it 'leaves an unchanged file untouched on a second sync' do
      sandbox.sync

      expect { sandbox.sync }.not_to(change { File.stat('tmp/mutants/1/app/price.rb').ctime })
    end

    it 'recopies a file changed in the checkout' do
      sandbox.sync
      write_files('app/price.rb' => "PRICE\n")

      sandbox.sync

      expect(File.read('tmp/mutants/1/app/price.rb')).to eq("PRICE\n")
    end

    it 'restores a file modified inside the sandbox' do
      sandbox.sync
      write_files('tmp/mutants/1/app/price.rb' => "mutant\n")

      sandbox.sync

      expect(File.read('tmp/mutants/1/app/price.rb')).to eq("price\n")
    end

    it 'carries a mode-only change in the checkout' do
      write_files('bin/setup' => '')
      sandbox.sync
      File.chmod(0o755, 'bin/setup')

      sandbox.sync

      expect(File.stat('tmp/mutants/1/bin/setup').mode & 0o777).to eq(0o755)
    end

    it 'replaces a sandbox directory with the file that took its place in the checkout' do
      write_files('app/legacy/price.rb' => '')
      sandbox.sync
      FileUtils.rm_r('app/legacy')
      write_files('app/legacy' => "legacy\n")

      sandbox.sync

      expect(File.read('tmp/mutants/1/app/legacy')).to eq("legacy\n")
    end

    it 'removes a file deleted from the checkout, keeping the sandbox tmp' do
      sandbox.sync
      write_files('tmp/mutants/1/tmp/cache/bootsnap' => '')
      FileUtils.rm('app/price.rb')

      sandbox.sync

      expect(File).not_to exist('tmp/mutants/1/app/price.rb')
      expect(File).to exist('tmp/mutants/1/tmp/cache/bootsnap')
    end
  end

  describe '#mutate and #restore' do
    it 'writes a source into the copy and puts the checkout version back' do
      sandbox.sync

      sandbox.mutate('app/price.rb', "mutant\n")
      expect(File.read('tmp/mutants/1/app/price.rb')).to eq("mutant\n")
      expect(File.read('app/price.rb')).to eq("price\n")

      sandbox.restore('app/price.rb')
      expect(File.read('tmp/mutants/1/app/price.rb')).to eq("price\n")
    end
  end

  def files_in_sandbox
    folder = sandbox.path
    Dir.glob('**/*', File::FNM_DOTMATCH, base: folder).select { |path| File.file?(File.join(folder, path)) }.sort
  end
end
