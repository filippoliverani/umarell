# frozen_string_literal: true

module Umarell
  # How a project keeps and runs its specs. Everything umarell knows about a test framework is one row of SUITES
  SpecSuite = Data.define(:folder, :names, :aliases, :command, :options) do
    def self.of(project)
      self::SUITES.find { |suite| File.directory?(File.join(project, suite.folder)) } || self::SUITES.first
    end

    def given(paths)
      paths.select { |path| path.start_with?("#{folder}/") && named?(File.basename(path)) }
    end

    # Where the specs of a source would be, given its path below the folder its kind of source lives in
    def specs_of(source)
      stem = source.delete_suffix('.rb')
      renamed = aliases.filter_map { |from, to| stem.sub(from, to) if stem.start_with?("#{from}/") }
      [stem, *renamed].product(names).map do |path, pattern|
        File.join(folder, File.dirname(path), format(pattern, File.basename(path))).sub('/./', '/')
      end
    end

    private

    def named?(basename)
      names.any? { |pattern| File.fnmatch?(format(pattern, '*'), basename, File::FNM_DOTMATCH) }
    end
  end

  SpecSuite::SUITES = [
    SpecSuite.new(folder: 'spec', names: ['%s_spec.rb'], aliases: { 'controllers' => 'requests' },
                  command: %w[bundle exec rspec], options: %w[--fail-fast --order defined])
  ].freeze
end
