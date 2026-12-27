# frozen_string_literal: true

require 'json'
require 'prism'
require 'tmpdir'

describe Umarell::MutationCheck do
  let(:sandboxes) { Umarell::Sandbox.all(Umarell::MutationSettings.new) }

  around do |example|
    Dir.mktmpdir do |dir|
      Dir.chdir(dir) do
        init_repository
        example.run
      end
    end
  end

  describe '#call' do
    let(:edited_price) { "class Price\n  def total\n    12\n  end\nend\n" }

    before do
      write_files('app/price.rb' => "class Price\n  def total\n    10\n  end\nend\n")
      commit_all
    end

    it 'runs the specs against each hunk of a modified file reverted to its base and reports the survivors' do
      write_files('app/price.rb' => edited_price)
      runner = SpecRunner.for('app/price.rb', mutants_pass: true)

      expect(verdicts('app/price.rb', runner)).to eq([['app/price.rb:3 revert 1-line hunk', false]])
      expect(runner.mutants).to eq(["class Price\n  def total\n    10\n  end\nend\n"])
      expect(File.read('app/price.rb')).to eq(edited_price)
      expect(File.read('tmp/mutants/1/app/price.rb')).to eq(edited_price)
    end

    it 'tells how many mutants it has tried' do
      write_files('app/price.rb' => edited_price)
      counts = []
      tried = ->(done, total) { counts << [done, total] }

      check('app/price.rb', tried:).call(sandboxes, &SpecRunner.for('app/price.rb', mutants_pass: true))

      expect(counts).to eq([[0, 1], [1, 1]])
    end

    it 'replaces each method body of a new file with nil, keeping receiver, parameters and setter names' do
      write_files('app/discount.rb' => <<~RUBY)
        class Discount
          def self.for(order:, rate: 0.1)
            order * rate
          end

          def rate=(value)
            @rate = value
          end

          def empty?; end
        end
      RUBY
      runner = SpecRunner.for('app/discount.rb', mutants_pass: false)

      expect(verdicts('app/discount.rb', runner)).to eq(
        [['app/discount.rb:2 nil body of #for', true], ['app/discount.rb:6 nil body of #rate=', true]]
      )
      expect(runner.mutants).to eq([<<~FOR, <<~RATE])
        class Discount
          def self.for(order:, rate: 0.1); nil; end

          def rate=(value)
            @rate = value
          end

          def empty?; end
        end
      FOR
        class Discount
          def self.for(order:, rate: 0.1)
            order * rate
          end

          def rate=(value); nil; end

          def empty?; end
        end
      RATE
      expect(runner.mutants).to all(satisfy('parse as Ruby') { |source| Prism.parse(source).success? })
    end

    it 'replaces the right method body when multibyte characters precede it' do
      write_files('app/euro.rb' => "class Euro\n  SYMBOL = '€'\n\n  def total(x)\n    x\n  end\nend\n")
      runner = SpecRunner.for('app/euro.rb', mutants_pass: false)

      verdicts('app/euro.rb', runner)

      expect(runner.mutants).to eq(["class Euro\n  SYMBOL = '€'\n\n  def total(x); nil; end\nend\n"])
    end

    it 'reverts each hunk of a modified file on its own, at its own line numbers' do
      write_files('app/price.rb' => "class Price\n  def total\n    10\n  end\n\n  def name\n    :price\n  end\nend\n")
      commit_all
      write_files('app/price.rb' => "class Price\n  def total\n    12\n  end\n\n  def name\n    :price\n  end\n\n  " \
                                    "def tax\n    2\n  end\nend\n")
      runner = SpecRunner.for('app/price.rb', mutants_pass: true)

      expect(verdicts('app/price.rb', runner).map(&:first)).to eq(
        ['app/price.rb:3 revert 1-line hunk', 'app/price.rb:9 revert 4-line hunk']
      )
      expect(runner.mutants).to eq(
        ["class Price\n  def total\n    10\n  end\n\n  def name\n    :price\n  end\n\n  def tax\n    2\n  end\nend\n",
         "class Price\n  def total\n    12\n  end\n\n  def name\n    :price\n  end\nend\n"]
      )
    end

    it 'skips hunks that add only comments or blank lines' do
      write_files('app/price.rb' => "# Money\n\nclass Price\n  def total\n    10\n  end\nend\n")
      runner = SpecRunner.for('app/price.rb', mutants_pass: true)

      expect(verdicts('app/price.rb', runner)).to eq([])
    end

    it 'reports no mutants when the specs fail before any mutation, and runs no mutant after that' do
      write_files('app/price.rb' => edited_price)
      runner = SpecRunner.new('app/price.rb') { false }

      expect(check('app/price.rb').call(sandboxes, &runner)).to be_nil
      expect(runner.calls).to eq([[['a_spec.rb'], :unmutated]])
    end

    it 'restores the sandbox copy when the spec run raises' do
      write_files('app/price.rb' => edited_price)

      expect { check('app/price.rb').call(sandboxes) { raise Interrupt } }.to raise_error(Interrupt)
      expect(File.read('tmp/mutants/1/app/price.rb')).to eq(edited_price)
    end

    def verdicts(source, runner)
      check(source).call(sandboxes, &runner).map { |mutant, killed| [mutant.to_s, killed] }
    end

    def check(source, **)
      described_class.new(Umarell::Mutants.new([source], base: 'HEAD').to_a,
                          Umarell::SpecCoverage::AllSpecs.new(['a_spec.rb']), **)
    end
  end

  describe '#call with the coverage of a recorded spec run' do
    let(:both) { ['spec/price_spec.rb', 'spec/tax_spec.rb'] }
    # The hits per line of app/price.rb: each spec runs one of the two edited lines, 3 and 7
    let(:each_its_own_line) do
      { 'spec/price_spec.rb' => { 'app/price.rb' => [1, 1, 3, nil, nil, 1, 0, nil, nil] },
        'spec/tax_spec.rb' => { 'app/price.rb' => [1, 1, 0, nil, nil, 1, 2, nil, nil] } }
    end
    let(:every_spec_for_every_mutant) { [[both, :unmutated], [both, :mutant], [both, :mutant]] }

    before do
      write_files('.gitignore' => "/coverage\n/tmp\n", 'app/price.rb' => price(10, 1))
      commit_all
      write_files('app/price.rb' => price(12, 2))
    end

    it 'runs each mutant only against the specs that executed its lines, after one unmutated run per selection' do
      record_spec_run(each_its_own_line)
      calls, verdicts = run_check(both)

      expect(calls).to eq([[['spec/price_spec.rb'], :unmutated], [['spec/tax_spec.rb'], :unmutated],
                           [['spec/price_spec.rb'], :mutant], [['spec/tax_spec.rb'], :mutant]])
      expect(verdicts).to eq([['app/price.rb:3 revert 1-line hunk', false],
                              ['app/price.rb:7 revert 1-line hunk', false]])
      expect(Umarell::SpecCoverage.load(specs: both)).to be_selected
    end

    it 'reports a mutant as unproven, not killed, when its selected specs also fail unmutated in the sandbox' do
      record_spec_run(each_its_own_line)
      runner = SpecRunner.new('app/price.rb') do |specs, state|
        specs == ['spec/price_spec.rb'] && state == :unmutated
      end
      _calls, verdicts = run_check(both, runner)

      expect(verdicts).to eq([['app/price.rb:3 revert 1-line hunk', true],
                              ['app/price.rb:7 revert 1-line hunk', :unproven]])
    end

    it 'counts an unproven mutant as tried' do
      record_spec_run(each_its_own_line)
      runner = SpecRunner.new('app/price.rb') { |specs, _state| specs == ['spec/price_spec.rb'] }
      counts = []

      run_check(both, runner, tried: ->(done, total) { counts << [done, total] })

      expect(counts).to eq([[0, 2], [1, 2], [2, 2]])
    end

    it 'runs the spec files of the process that executed the mutant lines most often first' do
      record_spec_run({ 'spec/cart_spec.rb' => { 'app/price.rb' => [1, 1, 1, nil, nil, 1, 0, nil, nil] },
                        'spec/price_spec.rb' => { 'app/price.rb' => [1, 1, 5, nil, nil, 1, 0, nil, nil] },
                        'spec/total_spec.rb' => { 'app/price.rb' => [1, 1, 3, nil, nil, 1, 2, nil, nil] } })
      calls, = run_check(['spec/cart_spec.rb', 'spec/price_spec.rb', 'spec/total_spec.rb'])

      ranked = ['spec/price_spec.rb', 'spec/total_spec.rb', 'spec/cart_spec.rb']
      expect(calls).to eq([[ranked, :unmutated], [['spec/total_spec.rb'], :unmutated],
                           [ranked, :mutant], [['spec/total_spec.rb'], :mutant]])
    end

    it 'runs one unmutated run for selections of the same spec files ranked in a different order' do
      record_spec_run({ 'spec/price_spec.rb' => { 'app/price.rb' => [1, 1, 5, nil, nil, 1, 1, nil, nil] },
                        'spec/tax_spec.rb' => { 'app/price.rb' => [1, 1, 1, nil, nil, 1, 5, nil, nil] } })
      calls, = run_check(both)

      expect(calls).to eq([[both, :unmutated], [both, :mutant], [both.reverse, :mutant]])
    end

    it 'reports a mutant as unproven when the same spec files ranked in a different order fail unmutated' do
      write_files('app/price.rb' => price(12, 2).sub('Price', 'Price < Object'))
      record_spec_run({ 'spec/cart_spec.rb' => { 'app/price.rb' => [1, 1, 0, nil, nil, 1, 0, nil, nil] },
                        'spec/price_spec.rb' => { 'app/price.rb' => [1, 1, 5, nil, nil, 1, 1, nil, nil] },
                        'spec/tax_spec.rb' => { 'app/price.rb' => [1, 1, 1, nil, nil, 1, 5, nil, nil] } })
      runner = SpecRunner.new('app/price.rb') { |specs, state| state == :unmutated && specs.sort != both }
      _calls, verdicts = run_check(['spec/cart_spec.rb', *both], runner)

      expect(verdicts).to eq([['app/price.rb:1 revert 1-line hunk', true],
                              ['app/price.rb:3 revert 1-line hunk', :unproven],
                              ['app/price.rb:7 revert 1-line hunk', :unproven]])
    end

    it 'runs a mutant with no executable line against every spec of the processes that loaded its file' do
      loaded = { 'app/price.rb' => [1, 1, nil, nil, nil, 1, 0, nil, nil] }
      record_spec_run({ 'spec/price_spec.rb' => loaded, 'spec/tax_spec.rb' => {}, 'spec/total_spec.rb' => loaded })
      calls, = run_check([*both, 'spec/total_spec.rb'])

      selection = ['spec/price_spec.rb', 'spec/total_spec.rb']
      expect(calls).to eq([[selection, :unmutated], [selection, :mutant]])
    end

    it 'runs a mutant that does not parse against every spec of the processes that loaded its file' do
      commit_all
      write_files('app/price.rb' => "class Price\n  def total\n    if ready?\n    12\n    end\n  end\n\n  " \
                                    "def tax\n    2\n  end\nend\n")
      record_spec_run({ 'spec/price_spec.rb' => { 'app/price.rb' => [1, 1, 0, 0, nil, nil, nil, 1, 1, nil, nil] },
                        'spec/tax_spec.rb' => {} })
      calls, = run_check(both)

      expect(calls).to eq([[['spec/price_spec.rb'], :unmutated], [['spec/price_spec.rb'], :mutant],
                           [['spec/price_spec.rb'], :mutant]])
    end

    it 'runs a mutant against the processes that executed the statement its blank-coverage lines continue' do
      write_files('app/price.rb' => mapped_total(10, 'max'))
      commit_all
      write_files('app/price.rb' => mapped_total(12, 'sum'))
      record_spec_run({ 'spec/price_spec.rb' => { 'app/price.rb' => [1, 1, 1, 0, nil, nil, nil] },
                        'spec/tax_spec.rb' => {} })
      calls, verdicts = run_check(both)

      expect(calls).to eq([[['spec/price_spec.rb'], :unmutated], [['spec/price_spec.rb'], :mutant]])
      expect(verdicts).to eq([['app/price.rb:4 revert 2-line hunk', false]])
    end

    it 'runs a method mutant of a new file only against the processes that executed its body, not its def line' do
      write_files('app/discount.rb' => "class Discount\n  def rate\n    0.1\n  end\n\n  def total\n    5\n  end\nend\n")
      record_spec_run({ 'spec/price_spec.rb' => { 'app/discount.rb' => [1, 1, 0, nil, nil, 1, 2, nil, nil] },
                        'spec/tax_spec.rb' => { 'app/discount.rb' => [1, 1, 0, nil, nil, 1, 0, nil, nil] } })
      calls, verdicts = run_check(both, SpecRunner.new('app/discount.rb') { true })

      expect(calls).to eq([[['spec/price_spec.rb'], :unmutated], [['spec/price_spec.rb'], :mutant]])
      expect(verdicts).to eq([['app/discount.rb:2 nil body of #rate', nil],
                              ['app/discount.rb:6 nil body of #total', false]])
    end

    it 'uses a recorded run that ran more spec files, running each mutant only against the specs to run' do
      record_spec_run({ ['spec/cart_spec.rb', 'spec/price_spec.rb'] => each_its_own_line.fetch('spec/price_spec.rb'),
                        ['spec/order_spec.rb', 'spec/tax_spec.rb'] => each_its_own_line.fetch('spec/tax_spec.rb') })
      calls, = run_check(both)

      expect(calls).to eq([[['spec/price_spec.rb'], :unmutated], [['spec/tax_spec.rb'], :unmutated],
                           [['spec/price_spec.rb'], :mutant], [['spec/tax_spec.rb'], :mutant]])
    end

    it 'runs every spec for every mutant when no run is recorded' do
      expect(run_check(both).first).to eq(every_spec_for_every_mutant)
      expect(Umarell::SpecCoverage.load(specs: both)).not_to be_selected
    end

    it 'runs every spec for every mutant when the recorded run failed' do
      record_spec_run(each_its_own_line, suite: finished_suite(failures: 1))

      expect(run_check(both).first).to eq(every_spec_for_every_mutant)
    end

    it 'runs every spec for every mutant when the recorded run skipped loaded examples' do
      record_spec_run(each_its_own_line, suite: finished_suite(examples_run: 2))

      expect(run_check(both).first).to eq(every_spec_for_every_mutant)
    end

    it 'runs every spec for every mutant when a recorded run file is truncated' do
      record_spec_run(each_its_own_line)
      File.truncate('coverage/spec_runs/2.json', 30)

      expect(run_check(both).first).to eq(every_spec_for_every_mutant)
    end

    it 'runs every spec for every mutant when a recorded run file cannot be read' do
      record_spec_run(each_its_own_line)
      FileUtils.rm('coverage/spec_runs/2.json')
      FileUtils.mkdir('coverage/spec_runs/2.json')

      expect(run_check(both).first).to eq(every_spec_for_every_mutant)
    end

    it 'runs every spec for every mutant when a recorded run file lacks a field' do
      record_spec_run(each_its_own_line)
      record = JSON.parse(File.read('coverage/spec_runs/2.json')).except('fingerprint')
      write_files('coverage/spec_runs/2.json' => JSON.generate(record))

      expect(run_check(both).first).to eq(every_spec_for_every_mutant)
    end

    it 'runs every spec for every mutant when the recorded coverage has an unexpected shape' do
      record_spec_run(each_its_own_line.merge('spec/tax_spec.rb' => { 'app/price.rb' => { 'total' => 3 } }))

      expect(run_check(both).first).to eq(every_spec_for_every_mutant)
    end

    it 'runs every spec for every mutant when a source changed while the recorded run was running' do
      record_spec_run(each_its_own_line) { write_files('app/price.rb' => price(13, 2)) }

      expect(run_check(both).first).to eq(every_spec_for_every_mutant)
    end

    it 'runs every spec for every mutant when a factory changed after the recorded run' do
      write_files('spec/factories/prices.rb' => 'committed')
      git('add', 'spec/factories/prices.rb')
      git('commit', '--quiet', '--message', 'Factory')
      record_spec_run(each_its_own_line)
      write_files('spec/factories/prices.rb' => 'edited')

      expect(run_check(both).first).to eq(every_spec_for_every_mutant)
    end

    it 'runs every spec for every mutant when a new untracked file appeared after the recorded run' do
      record_spec_run(each_its_own_line)
      write_files('config.yml' => "rate: 2\n")

      expect(run_check(both).first).to eq(every_spec_for_every_mutant)
    end

    it 'runs every spec for every mutant when a commit was made after the recorded run' do
      record_spec_run(each_its_own_line)
      git('commit', '--quiet', '--allow-empty', '--message', 'Later')

      expect(run_check(both).first).to eq(every_spec_for_every_mutant)
    end

    it 'runs every spec for every mutant when the recorded run had other spec files' do
      write_files('spec/tax_spec.rb' => '')
      record_spec_run(each_its_own_line.slice('spec/price_spec.rb'))

      expect(run_check(both).first).to eq(every_spec_for_every_mutant)
    end

    def price(total, tax)
      format("class Price\n  def total\n    %<total>d\n  end\n\n  def tax\n    %<tax>d\n  end\nend\n", total:, tax:)
    end

    def mapped_total(factor, reduction)
      format("class Price\n  def total(items)\n    items.map do |item|\n      item * %<factor>d\n    " \
             "end.%<reduction>s\n  end\nend\n", factor:, reduction:)
    end

    # The spec runs the check made, and its verdicts
    def run_check(specs, runner = SpecRunner.new('app/price.rb') { true }, **)
      mutants = Umarell::Mutants.new([runner.path], base: 'HEAD').to_a
      results = described_class.new(mutants, Umarell::SpecCoverage.load(specs:), **).call(sandboxes, &runner)
      [runner.calls, results.map { |mutant, killed| [mutant.to_s, killed] }]
    end
  end
end
