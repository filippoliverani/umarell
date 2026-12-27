# frozen_string_literal: true

# A matcher for the ways umarell stops a run before a tool starts
module Aborts
  # An abort: exit status 1 and a message on standard error
  def abort_with(message)
    output(message).to_stderr.and raise_error(SystemExit) { |error| expect(error.status).to eq(1) }
  end
end
