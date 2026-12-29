# frozen_string_literal: true

require_relative 'lib/umarell/version'

Gem::Specification.new do |s|
  s.name = 'umarell'
  s.version = Umarell::VERSION
  s.platform = Gem::Platform::RUBY
  s.required_ruby_version = '>= 3.3'
  s.authors = ['Filippo Liverani']
  s.description = 'An all-in-one quality gate for the Ruby or Rails code a coding agent, or you, changed. One ' \
                  'command runs bundler-audit, brakeman, rubocop, erb_lint and reek, and, when they are ' \
                  'installed, trufflehog, shellcheck, hadolint, actionlint, zizmor, biome, herb-lint, npm audit, ' \
                  'jscpd and qlty. It lists the suppressions the change adds, changed lines no spec ran and changes ' \
                  'no spec notices. Each tool keeps its own configuration, and the exit status is non-zero when ' \
                  'one of them fails.'

  s.email = '1382917+filippoliverani@users.noreply.github.com'
  s.files = `git ls-files exe lib config docs LICENSE.txt README.md CHANGELOG.md`.split("\n")
  s.bindir = 'exe'
  s.executables = ['umarell']
  s.require_path = 'lib'
  s.extra_rdoc_files = ['LICENSE.txt', 'README.md']
  s.homepage = 'https://umarell.filippoliverani.com'
  s.licenses = ['MIT']
  s.metadata = {
    'bug_tracker_uri' => 'https://github.com/filippoliverani/umarell/issues',
    'changelog_uri' => 'https://github.com/filippoliverani/umarell/blob/main/CHANGELOG.md',
    'rubygems_mfa_required' => 'true',
    'source_code_uri' => 'https://github.com/filippoliverani/umarell'
  }
  s.summary = 'All-in-one quality gate for the Ruby code a coding agent, or you, changed: up to twenty checks, ' \
              'plus coverage and mutation checks'

  s.add_dependency('brakeman', '>= 5.0')
  s.add_dependency('bundler-audit', '>= 0.9')
  s.add_dependency('erb_lint', '>= 0.7.0')
  s.add_dependency('prism', '>= 1.5')
  s.add_dependency('reek', '>= 6.0')
  s.add_dependency('rubocop', '>= 1.72.1')
  s.add_dependency('rubocop-capybara', '>= 2.22')
  s.add_dependency('rubocop-factory_bot', '>= 2.27')
  s.add_dependency('rubocop-minitest', '>= 0.37')
  s.add_dependency('rubocop-performance', '>= 1.24')
  s.add_dependency('rubocop-rails', '>= 2.30')
  s.add_dependency('rubocop-rake', '>= 0.7')
  s.add_dependency('rubocop-rspec', '>= 3.5')
  s.add_dependency('rubocop-rspec_rails', '>= 2.31')
  s.add_dependency('undercover', '>= 0.10.0')
end
