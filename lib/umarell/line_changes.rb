# frozen_string_literal: true

require_relative 'git'

module Umarell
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

    # True when the hunk only deletes lines
    def deletion?
      added.empty?
    end

    # The numbers of the lines it adds, in the file as it is
    def span
      start...(start + length)
    end
  end

  Hunk::HEADER = /\A@@ -\d+(?:,\d+)? \+(?<start>\d+)(?:,(?<length>\d+))? @@/

  # What a change did inside one file since a commit
  class LineChanges
    DIFF = %w[diff -U0 --inter-hunk-context=0 --text --no-color --no-ext-diff].freeze

    def initialize(base)
      @base = base
    end

    def new_file?(path)
      Git.list('ls-tree', '-z', '--name-only', @base, '--', path).empty?
    end

    def hunks(path)
      diff = Git.read(*DIFF, @base, '--', path).scrub
      diff.lines.slice_before(Hunk::HEADER).drop(1).map { |lines| Hunk.parse(lines) }
    end

    # The numbers of the lines the file has now and lacked at the commit. git diff says nothing about an
    # untracked file: a new file adds every line
    def added(path)
      new_file?(path) ? [*1..File.foreach(path).count] : hunks(path).flat_map { |hunk| hunk.span.to_a }
    end
  end
end
