# frozen_string_literal: true

require_relative 'command'

module Umarell
  # Runs trufflehog and says where each secret is: what the tool itself prints on a find holds the secret
  module Secrets
    module_function

    def analysis(tool, request, paths)
      result = tool.command(request, paths).run
      [located(result, tool.offenses(result.stdout))]
    end

    # The result with a line per secret, and trufflehog's log when it did not pass
    def located(result, offenses)
      stdout = offenses.map { |offense| "#{offense}\n" }.join
      result.with(stdout:, stderr: result.success? ? '' : result.stderr, offenses:)
    end
  end
end
