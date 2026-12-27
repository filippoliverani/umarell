# frozen_string_literal: true

module Umarell
  # Seconds on a clock that never goes back
  module Clock
    module_function

    def now
      Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end

    def since(started)
      now - started
    end
  end
end
