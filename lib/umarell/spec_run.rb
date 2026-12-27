# frozen_string_literal: true

require 'prism'

module Umarell
  # Where the statements of a source start
  module Statements
    module_function

    # True when the line is neither blank nor a comment
    def code?(line)
      line.strip.match?(/\A[^#]/)
    end

    def code_among?(lines)
      lines.any? { |line| code?(line) }
    end

    # The first line of the innermost statement each line of code belongs to
    def starts(source)
      code = source.lines.each.with_index(1).filter_map { |line, number| number if code?(line) }
      all(Prism.parse(source).value).map { |statement| starts_within(statement.location, code) }.reduce({}, :merge!)
    end

    def starts_within(location, code)
      start = location.start_line
      (code & [*start..location.end_line]).to_h { |line| [line, start] }
    end

    # A statement comes before the ones inside it
    def all(node)
      nested = node.compact_child_nodes.flat_map { |child| all(child) }
      node.is_a?(Prism::StatementsNode) ? [*node.body, *nested] : nested
    end
  end

  # The lines a mutant touches, each with the line its statement starts on: SimpleCov counts a statement that
  # spans several lines on some of them only
  class MutatedLines
    def initialize(mutant)
      @mutant = mutant
    end

    def path
      @path ||= File.expand_path(@mutant.path)
    end

    # True when a process with these hits per line ran the mutated code. For a mutant that does not parse, or
    # with no executable line, loading the file is enough
    def reached?(hits)
      return true unless Prism.parse(@mutant.source).success?

      touched = on_lines(hits)
      touched.none? || touched.compact.any?(&:positive?)
    end

    def count(hits)
      on_lines(hits).compact.sum
    end

    private

    def on_lines(hits)
      @mutant.lines.map { |line| hits[line - 1] || hits[starts.fetch(line, line) - 1] }
    end

    def starts
      @starts ||= Statements.starts(File.read(path, encoding: Encoding::UTF_8))
    end
  end

  # One process of a recorded spec run: its spec files, and the hits per line of the files it loaded
  SpecRun = Data.define(:run_id, :spec_files, :passed, :fingerprint, :coverage) do
    # Reads a record and its share of SimpleCov's result set; raises when either has another shape
    def self.parse(record, resultset)
      record => { run_id: String => run_id, worker_id: String => worker_id, spec_files: Array => spec_files,
                  passed: true | false, fingerprint: String }
      new(**record.except(:worker_id), spec_files: spec_files.sort, coverage: coverage(resultset, run_id, worker_id))
    end

    def self.coverage(resultset, run_id, worker_id)
      entries = resultset.values.select { |entry| entry in { run_id: ^run_id, worker_id: ^worker_id } }
      entries.map { |entry| hits_by_path(entry) }
    end

    def self.hits_by_path(entry)
      entry => { coverage: Hash => files }
      files.to_h { |path, file| [path.to_s, hits_per_line(file)] }
    end

    def self.hits_per_line(file)
      file => { lines: Array => lines }
      lines.each { |hits| hits => Integer | nil }
    end

    # The runs that executed the lines, the one that did it most often first
    def self.reaching(runs, lines)
      runs.select { |run| run.reaches?(lines) }.sort_by { |run| run.rank(lines) }
    end

    def reaches?(lines)
      loaded(lines).any? { |hits| lines.reached?(hits) }
    end

    def rank(lines)
      [-loaded(lines).sum { |hits| lines.count(hits) }, spec_files]
    end

    private

    def loaded(lines)
      coverage.filter_map { |hits_by_path| hits_by_path[lines.path] }
    end
  end
end
