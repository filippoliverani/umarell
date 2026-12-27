# frozen_string_literal: true

require_relative 'changes'
require_relative 'command'
require_relative 'mutants'
require_relative 'mutation_check'
require_relative 'sandbox'
require_relative 'spec_coverage'
require_relative 'spec_map'
require_relative 'targets'

module Umarell
  # Runs the specs against each change undone, in sandboxes, and reports the changes no spec noticed
  module Mutations
    NOTHING_PROVEN = 'the specs fail before any mutation, nothing to prove until they pass'
    SELECTIONS = {
      true => 'per mutant, from the recorded coverage run',
      false => 'every spec for every mutant, no usable recorded coverage run'
    }.freeze
    # What each verdict of the check prints, and the rule of its offense
    VERDICTS = {
      true => ['killed', nil],
      false => %w[SURVIVED survived],
      nil => ['SURVIVED, uncovered: no spec process executed these lines', 'survived-uncovered'],
      unproven: ['UNPROVEN: its specs fail in the sandbox without the mutation', 'unproven']
    }.freeze

    module_function

    def analysis(_tool, request, paths, &)
      specs = SpecMap.given_specs(paths)
      mutants = Mutants.new(paths - specs, base: Changes.new(request.base).merge_base)
      raise NothingToCheck, nothing_to_undo(mutants.deletions) if mutants.to_a.empty?

      [prove(mutants, specs, request.config.mutations, &)]
    end

    def nothing_to_undo(deletions)
      "no change to undo#{", changes that only delete lines: #{deletions}" unless deletions.zero?}"
    end

    # What the specs say about the mutants, or that they prove nothing
    def prove(mutants, specs, settings, &)
      coverage = SpecCoverage.load(specs:)
      verdicts = check(mutants, coverage, settings, &)
      return Result.failure(NOTHING_PROVEN) unless verdicts

      result(verdicts, header(specs, coverage), unchecked(mutants.deletions))
    end

    # The verdicts on the mutants. The block takes how many have been tried, as a text
    def check(mutants, coverage, settings)
      command = [*settings.command, '--fail-fast', '--order', 'defined']
      tried = ->(done, total) { yield "#{done} of #{total} changes tried" }
      MutationCheck.new(mutants.to_a, coverage, tried:).call(Sandbox.all(settings)) do |specs, sandbox|
        sandbox.run(*command, *specs).success?
      end
    end

    def header(specs, coverage)
      "Specs: #{specs.join(' ')}\nSpec selection: #{SELECTIONS.fetch(coverage.selected?)}\n"
    end

    # A survivor is advice, so the status is 0
    def result(verdicts, header, footer)
      lines = verdicts.map { |mutant, verdict| "#{mutant}: #{VERDICTS.fetch(verdict).first}\n" }
      stdout = [header, *lines, totals(verdicts.map(&:last)), footer].join
      Result.new(status: 0, stdout:, offenses: offenses(verdicts))
    end

    def totals(verdicts)
      survived = verdicts.count(false) + verdicts.count(nil)
      "Mutants: #{verdicts.size}, survived: #{survived}, unproven: #{verdicts.count(:unproven)}, advisory\n"
    end

    def unchecked(deletions)
      deletions.zero? ? '' : "Changes that only delete lines, not checked: #{deletions}\n"
    end

    def offenses(verdicts)
      verdicts.filter_map do |mutant, verdict|
        rule = VERDICTS.fetch(verdict).last
        mutant.offense(rule) if rule
      end
    end
  end
end
