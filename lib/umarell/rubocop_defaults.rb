# frozen_string_literal: true

module Umarell
  # The RuboCop configuration umarell brings to a project that has none
  module RubocopDefaults
    CONFIGS = File.expand_path('../../config', __dir__)

    module_function

    # Offers umarell's configuration as the user's own, the last place RuboCop looks: a nested .rubocop.yml
    # or a --config in .rubocop still wins. Nothing when RuboCop finds one for the project
    def command_options(request)
      require 'rubocop'
      finder = RuboCop::ConfigFinder
      return {} unless finder.find_config_path(File.expand_path(request.project)) == finder::DEFAULT_FILE

      { environment: { 'XDG_CONFIG_HOME' => File.join(CONFIGS, request.rails? ? 'rails' : 'ruby') } }
    end
  end
end
