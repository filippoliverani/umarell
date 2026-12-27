# frozen_string_literal: true

require 'tmpdir'

describe Umarell::Staging do
  let(:before_the_block) { [' A elsewhere.rb', ' A intent.rb', '?? untracked.rb'] }

  around do |example|
    Dir.mktmpdir do |dir|
      Dir.chdir(dir) do
        init_repository
        commit_all('Root')
        write_files('untracked.rb' => "1\n", 'intent.rb' => "2\n", 'elsewhere.rb' => "3\n")
        git('add', '-N', 'intent.rb', 'elsewhere.rb')
        example.run
      end
    end
  end

  it 'stages the given untracked files and every intent-to-add entry for the block, then puts the index back' do
    inside = nil

    described_class.with_new_files_staged(['untracked.rb', 'intent.rb']) { inside = git_status }

    expect(inside).to eq(['A  elsewhere.rb', 'A  intent.rb', 'A  untracked.rb'])
    expect(git_status).to eq(before_the_block)
  end

  it 'puts the index back when the block raises' do
    expect { described_class.with_new_files_staged(['untracked.rb', 'intent.rb']) { raise Interrupt } }
      .to raise_error(Interrupt)
    expect(git_status).to eq(before_the_block)
  end
end
