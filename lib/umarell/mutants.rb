# frozen_string_literal: true

require 'prism'

require_relative 'git'
require_relative 'offense'
require_relative 'spec_run'

module Umarell
  # One change to a source file that some spec should notice. Lines are the ones it touches in the file as it is
  Mutant = Data.define(:path, :line, :lines, :label, :source) do
    def to_s
      "#{path}:#{line} #{label}"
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

  # One changed place of a file, from git diff -U0
  Hunk = Data.define(:start, :length, :removed, :added) do
    def self.parse(lines)
      header = self::HEADER.match(lines.first)
      new(start: header[:start].to_i, length: (header[:length] || 1).to_i,
          removed: signed('-', lines), added: signed('+', lines))
    end

    def self.signed(sign, lines)
      lines.filter_map { |line| line[1..] if line.start_with?(sign) }
    end

    # True when the hunk adds something besides comments and blank lines
    def code?
      added.any? { |line| Statements.code?(line) }
    end

    # True when the hunk only deletes lines
    def deletion?
      added.empty?
    end

    # The mutant that undoes this hunk
    def revert(path, file_lines)
      before = start - 1
      finish = before + length
      source = [*file_lines[0, before], *removed, *file_lines[finish..]].join
      Mutant.new(path:, line: start, lines: start..finish, label: "revert #{length}-line hunk", source:)
    end
  end

  Hunk::HEADER = /\A@@ -\d+(?:,\d+)? \+(?<start>\d+)(?:,(?<length>\d+))? @@/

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
    DIFF = %w[diff -U0 --no-color --no-ext-diff].freeze

    def initialize(sources, base:)
      @sources = sources
      @base = base
    end

    def to_a
      @sources.flat_map { |path| new_file?(path) ? MethodBody.mutants(path) : hunk_mutants(path) }
    end

    # How many changes get no mutant because they only delete lines
    def deletions
      @sources.reject { |path| new_file?(path) }.flat_map { |path| hunks(path) }.count(&:deletion?)
    end

    private

    def new_file?(path)
      Git.list('ls-tree', '-z', '--name-only', @base, '--', path).empty?
    end

    def hunk_mutants(path)
      lines = File.readlines(path, encoding: Encoding::UTF_8)
      hunks(path).select(&:code?).map { |hunk| hunk.revert(path, lines) }
    end

    def hunks(path)
      diff = Git.read(*DIFF, @base, '--', path)
      diff.lines.slice_before(Hunk::HEADER).drop(1).map { |lines| Hunk.parse(lines) }
    end
  end
end
