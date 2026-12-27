# frozen_string_literal: true

require_relative 'command'

module Umarell
  # Runs one Qlty command and returns what it printed
  module Qlty
    module_function

    def run(command, *arguments, chdir:)
      Command.new('qlty', [command, '--json', '--quiet', '--no-upgrade-check', *arguments],
                  environment: { 'QLTY_TELEMETRY' => 'off' }, chdir:).run.checked.stdout
    end
  end
end
