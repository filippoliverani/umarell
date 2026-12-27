# frozen_string_literal: true

module Umarell
  # Umarell's own output lines. The opening line, the line above a tool's output and the totals start with MARKER;
  # the rows of the summary and the waiting line do not. They are coloured on a terminal that is not a dumb one, and
  # anywhere when FORCE_COLOR is set. NO_COLOR wins over both
  module Banner
    MARKER = '==> '
    # How a line is drawn: in umarell's accent, or for the state of the tool it is about, the most severe state
    # first. The terminal's own sixteen colours, so the lines follow its theme
    STYLES = { accent: '1;94', failed: '1;31', advisory: '33', passed: '32', skipped: '2' }.freeze

    module_function

    def style(role = :accent, output = $stdout, env = ENV)
      colour?(output, env) ? "\e[#{STYLES.fetch(role)}m%s\e[0m" : '%s'
    end

    def colour?(output, env)
      return false unless env.fetch('NO_COLOR', '').empty?
      return true unless ['', '0'].include?(env.fetch('FORCE_COLOR', ''))

      output.tty? && env['TERM'] != 'dumb'
    end

    def paint(text, role = :accent)
      format(style(role), text)
    end

    def heading(text, role = :accent)
      paint("#{MARKER}#{text}", role)
    end

    # The first line of a text run: the one tool it runs, or how many
    def running(names)
      heading("Running #{names.one? ? names.first : "#{names.size} tools"}")
    end

    def seconds(value)
      format('%.1fs', value)
    end

    # What a text run ends with: a table with one row per tool, then the totals when several tools ran
    def summary(outcomes, elapsed)
      states = outcomes.map(&:state)
      rows = columns(outcomes.map(&:cells)).zip(states).map { |row, state| paint(row, state) }
      states.size > 1 ? [*rows, totals(states.tally, elapsed)] : rows
    end

    # The rows as lines, each column as wide as its widest cell
    def columns(rows)
      widths = rows.transpose.map { |cells| cells.map(&:size).max }
      rows.map { |cells| aligned(cells, widths) }
    end

    def aligned(cells, widths)
      cells.zip(widths).map { |cell, width| cell.ljust(width) }.join('  ').rstrip
    end

    # How many tools ended in each state and how long the run took, drawn for the most severe state
    def totals(counts, elapsed)
      states = STYLES.keys & counts.keys
      tally = states.map { |state| "#{counts.fetch(state)} #{state}" }.join(', ')
      heading("#{tally} in #{seconds(elapsed)}", states.first)
    end
  end
end
