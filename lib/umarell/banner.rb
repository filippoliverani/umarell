# frozen_string_literal: true

module Umarell
  # Umarell's own output lines, coloured on a terminal that is not a dumb one, and anywhere when FORCE_COLOR is
  # set. NO_COLOR wins over both
  module Banner
    PLAIN = '~~~~~~~ [Umarell] %s'
    # How a line is drawn: in umarell's accent, or for the state of the tool it is about, the most severe state
    # first. The terminal's own sixteen colours, so the lines follow its theme
    STYLES = { accent: '1;94', failed: '1;31', advisory: '33', passed: '32', skipped: '2' }.freeze

    module_function

    def style(role = :accent, output = $stdout, env = ENV)
      colour?(output, env) ? "\e[#{STYLES.fetch(role)}m#{PLAIN}\e[0m" : PLAIN
    end

    def colour?(output, env)
      return false unless env.fetch('NO_COLOR', '').empty?
      return true unless ['', '0'].include?(env.fetch('FORCE_COLOR', ''))

      output.tty? && env['TERM'] != 'dumb'
    end

    def line(string, role = :accent)
      format(style(role), string)
    end

    # The first line of a text run: the one tool it runs, or how many
    def running(names)
      line("Running #{names.one? ? names.first : "#{names.size} tools"}")
    end

    def seconds(value)
      format('%.1fs', value)
    end

    # What a text run ends with: one line per tool, then the totals when several tools ran
    def summary(outcomes, elapsed)
      lines = outcomes.map(&:line)
      outcomes.size > 1 ? [*lines, totals(outcomes.map(&:state).tally, elapsed)] : lines
    end

    # How many tools ended in each state and how long the run took, drawn for the most severe state
    def totals(counts, elapsed)
      states = STYLES.keys & counts.keys
      tally = states.map { |state| "#{counts.fetch(state)} #{state}" }.join(', ')
      line("#{tally} in #{seconds(elapsed)}", states.first)
    end
  end
end
