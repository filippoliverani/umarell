# frozen_string_literal: true

module Umarell
  # Umarell's own output lines, coloured on a terminal unless NO_COLOR is set or the terminal is a dumb one
  module Banner
    PLAIN = '~~~~~~~ [Umarell] %s'
    # How a line is drawn: in umarell's accent, or for the state of the tool it is about, the most severe state
    # first. The terminal's own sixteen colours, so the lines follow its theme
    STYLES = { accent: '1;94', failed: '1;31', advisory: '33', passed: '32', skipped: '2' }.freeze

    module_function

    def style(role = :accent, output = $stdout, env = ENV)
      colour = output.tty? && env.fetch('NO_COLOR', '').empty? && env['TERM'] != 'dumb'
      colour ? "\e[#{STYLES.fetch(role)}m#{PLAIN}\e[0m" : PLAIN
    end

    def line(string, role = :accent)
      format(style(role), string)
    end

    # The first line of a text run: the one tool it runs, or how many
    def running(names)
      line("Running #{names.one? ? names.first : "#{names.size} tools"}")
    end

    # What a text run ends with: one line per tool, then the totals when several tools ran
    def summary(outcomes)
      lines = outcomes.map(&:line)
      outcomes.size > 1 ? [*lines, totals(outcomes.map(&:state).tally)] : lines
    end

    # How many tools ended in each state, drawn for the most severe one
    def totals(counts)
      states = STYLES.keys & counts.keys
      line(states.map { |state| "#{counts.fetch(state)} #{state}" }.join(', '), states.first)
    end
  end
end
