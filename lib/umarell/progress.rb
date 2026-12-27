# frozen_string_literal: true

require 'io/console'

require_relative 'banner'

module Umarell
  # The last line of a text run on a terminal while tools work: the tools it is waiting for, redrawn in place
  class Progress
    # Back to the first column, then clear the line
    ERASE = "\r\e[2K"
    DEFAULT_COLUMNS = 80

    # What a run has when its output is a pipe, a file or a dumb terminal: nothing to redraw
    class Silent
      def done(_name); end

      def note(_name, _text); end

      def above
        yield
      end
    end

    def self.for(names, output = $stdout, env = ENV)
      output.tty? && env['TERM'] != 'dumb' ? new(names, output) : Silent.new
    end

    def initialize(names, output)
      @waiting = names.dup
      @notes = {}
      @output = output
      @lock = Mutex.new
    end

    # A tool ended, in its own thread
    def done(name)
      above { @waiting.delete(name) }
    end

    # What a tool says about its progress, in its own thread, in place of what it said before
    def note(name, text)
      above { @notes[name] = text }
    end

    # Prints what the block prints where the line was, and draws the line again below it
    def above
      @lock.synchronize do
        @output.print ERASE
        yield
        @output.print line unless @waiting.empty?
      end
    end

    private

    def line
      Banner.paint(fitted("waiting for #{@waiting.map { |name| described(name) }.join(', ')}"))
    end

    def described(name)
      [name, @notes[name]].compact.join(', ')
    end

    # Cut before the terminal's last column: a line that wraps cannot be erased
    def fitted(text)
      text.size > room ? "#{text[0, [room - 1, 0].max]}…" : text
    end

    def room
      columns - 1
    end

    # A terminal that does not know its width says 0
    def columns
      width = @output.winsize.last
      width.zero? ? DEFAULT_COLUMNS : width
    end
  end
end
