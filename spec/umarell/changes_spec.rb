# frozen_string_literal: true

require 'tmpdir'

describe Umarell::Changes do
  around do |example|
    Dir.mktmpdir do |dir|
      Dir.chdir(dir) do
        init_repository
        example.run
      end
    end
  end

  it 'keeps committed and untracked paths exactly as git names them' do
    commit_all('Root')
    git('switch', '--quiet', '--create', 'topic')
    write_files('committed.rb' => '')
    commit_all('Add')
    write_files('café .rb' => '')

    expect(described_class.new.files).to eq(['café .rb', 'committed.rb'])
  end

  it 'returns the commit the branch forked from, not the tip main moved to since' do
    fork = commit_all('Fork')
    git('switch', '--quiet', '--create', 'topic')
    commit_all('Branch')
    git('switch', '--quiet', 'main')
    commit_all('Main')
    git('switch', '--quiet', 'topic')

    expect(described_class.new.merge_base).to eq(fork)
  end

  it 'says to fetch more history when main and the branch share none' do
    commit_all('Branch')
    git('switch', '--quiet', '--orphan', 'unrelated')
    git('update-ref', 'refs/remotes/origin/main', commit_all('Unrelated root'))
    git('switch', '--quiet', 'main')

    expect { described_class.new.merge_base }
      .to raise_error(Umarell::Git::Error, %r{no common history between origin/main and HEAD})
  end

  it 'compares with the given ref instead of main' do
    commit_all('Root')
    git('switch', '--quiet', '--create', 'parent')
    write_files('parent.rb' => '')
    commit_all('Parent')
    git('switch', '--quiet', '--create', 'topic')
    write_files('topic.rb' => '')
    commit_all('Topic')

    expect(described_class.new.files).to eq(['parent.rb', 'topic.rb'])
    expect(described_class.new('parent').files).to eq(['topic.rb'])
  end

  it 'raises when git does not know the ref' do
    commit_all('Root')

    expect { described_class.new('origin/gone').base_ref }.to raise_error(Umarell::Git::Error, %r{origin/gone})
  end

  it 'falls back from origin/HEAD to origin/main to main' do
    root = commit_all('Root')
    expect(described_class.new.base_ref).to eq('main')

    git('update-ref', 'refs/remotes/origin/main', root)
    expect(described_class.new.base_ref).to eq('origin/main')

    git('update-ref', 'refs/remotes/origin/trunk', root)
    git('symbolic-ref', 'refs/remotes/origin/HEAD', 'refs/remotes/origin/trunk')
    expect(described_class.new.base_ref).to eq('origin/HEAD')
  end

  it 'lists a deleted file apart from the files that exist' do
    write_files('kept.rb' => '', 'gone.rb' => '')
    commit_all('Root')
    File.delete('gone.rb')
    File.write('kept.rb', 'changed')
    changes = described_class.new

    expect(changes.files).to eq(['kept.rb'])
    expect(changes.deleted).to eq(['gone.rb'])
  end
end
