# frozen_string_literal: true

module Umarell
  # The configuration file Rails generates for bundler-audit, which bundler-audit does not look for
  module BundlerAuditConfig
    OWN = '.bundler-audit.yml'
    RAILS = 'config/bundler-audit.yml'

    module_function

    # Bundler-audit resolves the path against the project it is given
    def options(request)
      own, rails = [OWN, RAILS].map { |name| File.file?(File.join(request.project, name)) }
      rails && !own ? ['--config', RAILS] : []
    end
  end
end
