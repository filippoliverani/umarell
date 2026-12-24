# frozen_string_literal: true

module Umarell
  # Umarell's own output lines, coloured on a terminal unless NO_COLOR is set
  module Banner
    PLAIN = '~~~~~~~ [Umarell] %s'
    COLOURED = "\e[1;94m#{PLAIN}\e[0m".freeze

    module_function

    def style(output = $stdout, env = ENV)
      output.tty? && env.fetch('NO_COLOR', '').empty? ? COLOURED : PLAIN
    end

    def line(string, style = Banner.style)
      format(style, string)
    end
  end
end
