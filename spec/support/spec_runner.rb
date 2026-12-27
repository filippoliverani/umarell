# frozen_string_literal: true

# Stands for the spec command of a mutation check on one file: keeps the runs it was asked for, and passes when
# its block says so
class SpecRunner
  attr_reader :path, :calls, :mutants

  def self.for(path, mutants_pass:)
    new(path) { |_specs, state| state == :unmutated || mutants_pass }
  end

  def initialize(path, &passes)
    @path = path
    @passes = passes
    @calls = []
    @mutants = []
  end

  def call(specs, sandbox)
    source = File.read(File.join(sandbox.path, path))
    state = source == File.read(path) ? :unmutated : :mutant
    mutants << source if state == :mutant
    answer(specs, state)
  end

  def to_proc
    method(:call).to_proc
  end

  private

  def answer(specs, state)
    calls << [specs, state]
    @passes.call(specs, state)
  end
end
