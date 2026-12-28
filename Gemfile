# frozen_string_literal: true

source "https://rubygems.org"

# Specify your gem's dependencies in steam_api_client.gemspec
gemspec

group :development, :test do
  # Rake task runner for the local `rake test` / `rake lint` tasks.
  gem "rake", "~> 13.0"

  # Ruby's bikeshed-proof linter and formatter.
  # See: [https://rubygems.org/gems/standard]
  gem "standard", "~> 1.4"

  # Code analysis (Flay, Flog, Reek): `bundle exec rubycritic lib`
  # See: [https://rubygems.org/gems/rubycritic]
  gem "rubycritic", "~> 5.0", require: false

  # Known advisories in Gemfile.lock: `bundle exec bundler-audit check --update`
  # See: [https://rubygems.org/gems/bundler-audit]
  gem "bundler-audit", require: false

  # Builds the API docs from the comments in lib/: `bundle exec yard doc`
  # (`bundle exec yard stats --list-undoc` only checks them)
  # See: [https://rubygems.org/gems/yard]
  gem "yard", "~> 0.9.47", require: false

  # Debugging tool for Ruby.
  # See: [https://rubygems.org/gems/debug]
  gem "debug", "~> 1.9"

  # Ruby's test framework.
  # See: [https://rubygems.org/gems/minitest]
  gem "minitest", "~> 6.1"

  # Stubs HTTP requests and blocks real connections in tests.
  # See: [https://rubygems.org/gems/webmock]
  gem "webmock", "~> 3.34"

  # The keep-alive adapter docs/USAGE.md recommends. Not a dependency of the gem:
  # the tests check that Client#close reaches its pool.
  # See: [https://rubygems.org/gems/faraday-net_http_persistent]
  gem "faraday-net_http_persistent", "~> 2.3", require: false
end

group :test do
  # A code coverage analysis tool for Ruby.
  # See: [https://rubygems.org/gems/simplecov]
  # 1.4 needs Ruby 3.4
  gem "simplecov", "~> 1.3.3", require: false
end
