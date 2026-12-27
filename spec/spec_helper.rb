# frozen_string_literal: true

require 'umarell'
require 'rspec'
require_relative 'support/aborts'
require_relative 'support/git_repository'
require_relative 'support/recorded_run'
require_relative 'support/spec_runner'

# The git repositories the specs build must not depend on the developer's git configuration
ENV.update('GIT_CONFIG_GLOBAL' => File::NULL, 'GIT_CONFIG_NOSYSTEM' => '1')

RSpec.configure do |config|
  config.expect_with :rspec do |expectations|
    expectations.include_chain_clauses_in_custom_matcher_descriptions = true
  end

  config.mock_with :rspec do |mocks|
    mocks.verify_partial_doubles = true
  end

  config.include Aborts
  config.include GitRepository
  config.include RecordedRun

  config.shared_context_metadata_behavior = :apply_to_host_groups

  # RSpec does not rescue SystemExit: an example that exits would end the run early and green
  config.around do |example|
    example.run
  rescue SystemExit => error
    raise "unexpected exit with status #{error.status}"
  end
end
