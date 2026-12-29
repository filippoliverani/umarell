# frozen_string_literal: true

module Umarell
  # How a project keeps and runs its specs. Everything umarell knows about a test framework is one row of SUITES
  SpecSuite = Data.define(:folder, :rails, :names, :helpers, :aliases, :command, :options) do
    def self.of(project)
      in_rails = File.directory?(File.join(project, 'app'))
      self::SUITES.find { |suite| suite.of?(project, in_rails) } || self::SUITES.first
    end

    # Rails is true or false for a suite of only one kind of project, and nil for one of both
    def of?(project, in_rails)
      [nil, in_rails].include?(rails) && File.directory?(File.join(project, folder))
    end

    def given(paths)
      paths.select { |path| path.start_with?("#{folder}/") && named?(File.basename(path)) }
    end

    # Where the specs of a source would be, given its path below the folder its kind of source lives in
    def specs_of(source)
      stem = source.delete_suffix('.rb')
      renamed = aliases.filter_map { |from, to| stem.sub(from, to) if stem.match?(from) }
      [stem, *renamed].product(names).map do |path, pattern|
        File.join(folder, File.dirname(path), format(pattern, File.basename(path))).sub('/./', '/')
      end
    end

    private

    def named?(basename)
      names.any? { |pattern| File.fnmatch?(format(pattern, '*'), basename, File::FNM_DOTMATCH) } &&
        !helpers.include?(basename)
    end
  end

  # Where the request spec of a controller is, under the controller's own name or the one rspec-rails generates
  SpecSuite::REQUESTS = {
    %r{\Acontrollers/} => 'requests/', %r{\Acontrollers/(.*)_controller\z} => 'requests/\1'
  }.freeze

  SpecSuite::SUITES = [
    SpecSuite.new(folder: 'spec', rails: nil, names: ['%s_spec.rb'], helpers: [],
                  aliases: SpecSuite::REQUESTS, command: %w[bundle exec rspec],
                  options: %w[--fail-fast --order defined]),
    SpecSuite.new(folder: 'test', rails: true, names: ['%s_test.rb'], helpers: [], aliases: {},
                  command: %w[bin/rails test], options: ['--fail-fast']),
    SpecSuite.new(folder: 'test', rails: false, names: ['%s_test.rb', 'test_%s.rb'], helpers: ['test_helper.rb'],
                  aliases: {}, command: %w[bundle exec minitest], options: [])
  ].freeze
end
