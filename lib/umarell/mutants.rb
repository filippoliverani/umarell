# frozen_string_literal: true

require 'prism'

require_relative 'line_changes'
require_relative 'offense'
require_relative 'spec_run'

module Umarell
  # One change to a source file that some spec should notice. Lines are the ones it touches in the file as it is
  Mutant = Data.define(:path, :line, :lines, :label, :source) do
    def to_s
      "#{path}:#{line} #{label}"
    end

    # The mutant that undoes a hunk of the file with these lines
    def self.reverting(hunk, path, file_lines)
      hunk => { start:, length:, removed: }
      before = start - 1
      finish = before + length
      source = [*file_lines[0, before], *removed, *file_lines[finish..]].join
      new(path:, line: start, lines: start..finish, label: "revert #{length}-line hunk", source:)
    end

    def offense(rule)
      Offense.new(tool: 'mutations', file: path, line:, rule:, message: label)
    end

    # Runs the block with the mutant in the sandbox's copy of its file
    def in(sandbox)
      sandbox.mutate(path, source)
      yield
    ensure
      sandbox.restore(path)
    end
  end

  # One method definition of a file
  MethodBody = Data.define(:node) do
    def self.mutants(path)
      source = File.read(path, encoding: Encoding::UTF_8)
      all(Prism.parse(source).value).map { |body| body.empty(path, source) }
    end

    # Every method with a body, in file order, nested ones included
    def self.all(node)
      nested = node.compact_child_nodes.flat_map { |child| all(child) }
      (node in Prism::DefNode[body: Prism::Node]) ? [new(node), *nested] : nested
    end

    # The mutant whose method does nothing
    def empty(path, source)
      location = node.location
      Mutant.new(path:, line: location.start_line, lines: body.start_line..body.end_line,
                 label: "nil body of ##{node.name}",
                 source: [source[...location.start_character_offset], stub,
                          source[location.end_character_offset..]].join)
    end

    private

    def body
      node.body.location
    end

    def stub
      receiver, parameters = [node.receiver, node.parameters].map { |part| part&.slice }
      "def #{"#{receiver}." if receiver}#{node.name}#{"(#{parameters})" if parameters}; nil; end"
    end
  end

  # The mutants of the changed sources: each changed place put back, and for a new file each method emptied
  class Mutants
    def initialize(sources, base:)
      @sources = sources
      @changes = LineChanges.new(base)
    end

    def to_a
      @to_a ||= @sources.flat_map do |path|
        @changes.new_file?(path) ? MethodBody.mutants(path) : hunk_mutants(path)
      end
    end

    # How many changes get no mutant because they only delete lines
    def deletions
      @sources.reject { |path| @changes.new_file?(path) }.flat_map { |path| @changes.hunks(path) }.count(&:deletion?)
    end

    private

    def hunk_mutants(path)
      lines = File.readlines(path, encoding: Encoding::UTF_8)
      code_hunks(path).map { |hunk| Mutant.reverting(hunk, path, lines) }
    end

    # The hunks that add something besides comments and blank lines
    def code_hunks(path)
      @changes.hunks(path).select { |hunk| Statements.code_among?(hunk.added) }
    end
  end
end
