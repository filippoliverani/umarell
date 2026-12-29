# frozen_string_literal: true

require 'tmpdir'

describe Umarell::SmellDelta do
  let(:parsers) { Umarell::Parsers }

  around do |example|
    Dir.mktmpdir do |dir|
      saved = ENV.to_h
      Dir.chdir(dir) do
        init_repository
        example.run
      end
    ensure
      ENV.replace(saved)
    end
  end

  before { write_files('.qlty/qlty.toml' => '', 'lib/tally.rb' => "class Tally\nend\n") }

  it 'returns the smells the head has and the base lacks, ignoring score changes, in file order' do
    commit_all
    head = [smell('function-complexity', 'High complexity (count = 25): total', 'lib/tally.rb:2'),
            smell('NestedIterators', 'Tally#spread contains iterators nested 2 deep', 'lib/tally.rb:20'),
            smell('TooManyStatements', 'Tally#average has approx 9 statements', 'lib/tally.rb:12')]
    base = [smell('function-complexity', 'High complexity (count = 20): total', 'lib/tally.rb:2')]

    expect(new_smells(['lib/tally.rb'], head:, base:)).to eq(
      [['lib/tally.rb', 12, 'TooManyStatements'], ['lib/tally.rb', 20, 'NestedIterators']]
    )
  end

  it 'tells apart smells on the same context by the names in their message' do
    commit_all
    base = [smell('ControlParameter', "Tally#run is controlled by argument 'force'", 'lib/tally.rb:3')]
    head = [*base, smell('ControlParameter', "Tally#run is controlled by argument 'dry_run'", 'lib/tally.rb:4')]

    expect(new_smells(['lib/tally.rb'], head:, base:)).to eq([['lib/tally.rb', 4, 'ControlParameter']])
  end

  it 'keys duplicated code on the files it spans' do
    write_files('lib/count.rb' => "class Count\nend\n")
    commit_all
    base = [duplication(['lib/tally.rb', 3], ['lib/tally.rb', 9])]
    head = [duplication(['lib/tally.rb', 4], ['lib/tally.rb', 10]),
            duplication(['lib/count.rb', 2], ['lib/tally.rb', 4])]

    expect(new_smells(['lib/count.rb', 'lib/tally.rb'], head:, base:)).to eq([['lib/count.rb', 2, 'similar-code']])
  end

  it 'lists a second smell that reads the same as one already in the file' do
    commit_all
    base = [smell('boolean-logic', 'Complex binary expression', 'lib/tally.rb:3')]
    head = [*base, smell('boolean-logic', 'Complex binary expression', 'lib/tally.rb:8')]

    expect(new_smells(['lib/tally.rb'], head:, base:)).to eq([['lib/tally.rb', 8, 'boolean-logic']])
  end

  it 'reports every smell of a file the base does not have, without analysing the base' do
    commit_all
    write_files('count.rb' => "class Count\nend\n")
    analysed = []
    runner = lambda do |paths, **|
      analysed << paths
      [smell('TooManyMethods', 'Count has at least 16 methods', 'count.rb:1')]
    end

    smells = described_class.new(['count.rb'], base: 'HEAD', runner:).call

    expect(smells.map { |found| found.offense.file }).to eq(['count.rb'])
    expect(analysed).to eq([['count.rb']])
  end

  it 'raises when git cannot resolve the base ref' do
    commit_all

    expect { described_class.new(['lib/tally.rb'], base: 'missing', runner: ->(*, **) { [] }).call }
      .to raise_error(Umarell::Git::Error, /missing/)
  end

  it 'checks out only the compared files of the base when no code is repeated' do
    write_files('lib/count.rb' => '')
    commit_all
    trees = []
    runner = ->(_paths, chdir:) { trees.push(Dir.children(File.join(chdir, 'lib')).sort) && [] }

    described_class.new(['lib/tally.rb'], base: 'HEAD', runner:).call

    expect(trees).to contain_exactly(%w[count.rb tally.rb], %w[tally.rb])
  end

  it 'leaves out code the base already repeats in a file that is not compared' do
    write_files('lib/count.rb' => '')
    commit_all
    runner = lambda do |_paths, chdir:|
      File.exist?(File.join(chdir, 'lib/count.rb')) ? [duplication(['lib/tally.rb', 3], ['lib/count.rb', 2])] : []
    end

    expect(described_class.new(['lib/tally.rb'], base: 'HEAD', runner:).call).to eq([])
  end

  it 'analyses the base of a symbolic link to a file that is not compared' do
    File.symlink('tally.rb', 'lib/link.rb')
    commit_all
    write_files('lib/tally.rb' => 'edited')

    expect(contents_analysed('lib/link.rb')).to contain_exactly("class Tally\nend\n", 'edited')
  end

  it 'analyses the base with its spec folder' do
    write_files('spec/tally_spec.rb' => 'committed')
    commit_all
    write_files('spec/tally_spec.rb' => 'edited')

    expect(contents_analysed('spec/tally_spec.rb')).to contain_exactly('committed', 'edited')
  end

  it 'analyses the base with the files git leaves out of an archive' do
    write_files('.gitattributes' => "lib/tally.rb export-ignore\n")
    commit_all
    write_files('lib/tally.rb' => 'edited')

    expect(contents_analysed('lib/tally.rb')).to contain_exactly("class Tally\nend\n", 'edited')
  end

  it 'analyses the base of a folder inside the repository' do
    write_files('gem/lib/count.rb' => 'committed')
    commit_all
    write_files('gem/lib/count.rb' => 'edited')

    Dir.chdir('gem') { expect(contents_analysed('lib/count.rb')).to contain_exactly('committed', 'edited') }
  end

  it 'leaves the repository as it was when a git hook names it in GIT_DIR' do
    commit_all
    FileUtils.mv('.git', 'repository')
    ENV.update('GIT_DIR' => File.expand_path('repository'), 'GIT_INDEX_FILE' => File.expand_path('repository/index'))
    files = %w[repository/config repository/index]

    expect { contents_analysed('lib/tally.rb') }.not_to(change { files.map { |file| File.binread(file) } })
  end

  # What the file holds in each tree the smells are looked for in
  def contents_analysed(path)
    [].tap do |contents|
      runner = ->(_paths, chdir:) { contents.push(File.read(File.join(chdir, path))) && [] }
      described_class.new([path], base: 'HEAD', runner:).call
    end
  end

  # The file, line and rule of each smell in head, the working tree's smells, that base does not account for
  def new_smells(paths, head:, base:)
    runner = ->(_paths, chdir:) { chdir == '.' ? head : base }
    described_class.new(paths, base: 'HEAD', runner:).call.map do |smell|
      smell.offense.to_h.values_at(:file, :line, :rule)
    end
  end

  def smell(rule, message, place)
    file, line = place.split(':')
    issue = { 'smell_type' => rule, 'message' => message, 'context' => '', 'source' => file, 'lines' => [line.to_i] }
    parsers.reek_smells(JSON.generate([issue])).first
  end

  def duplication(*places)
    first, *others = places.map { |path, line| { 'path' => path, 'range' => { 'startLine' => line } } }
    issue = { 'ruleKey' => 'similar-code', 'message' => 'Found 15 lines of similar code in 2 locations (mass = 40)',
              'category' => 'CATEGORY_DUPLICATION', 'effortMinutes' => 10, 'location' => first,
              'otherLocations' => others }
    parsers.qlty_smells(JSON.generate([issue])).first
  end
end
