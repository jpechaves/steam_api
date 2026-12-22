# frozen_string_literal: true

require_relative "lib/steam_api_client/version"

Gem::Specification.new do |spec|
  spec.name = "steam_api_client"
  spec.version = SteamApiClient::VERSION
  spec.authors = ["João Pedro"]
  spec.email = ["pedrochaveslimas3@gmail.com"]

  spec.summary = "A ruby client to fetch from the public Steam Web API"
  spec.description = <<~DESCRIPTION.tr("\n", " ").strip
    A Ruby client for the Steam Web API (player summaries, friends, levels, badges, bans, owned
    and recent games, achievements, stats, wishlists, followed games, vanity URLs, the app list,
    app news, app schemas, global achievements, current players) and the Storefront API (app and
    package details, DLC, store search, featured apps and categories). Results come back as plain
    Ruby Data objects with snake_case fields, and HTTP failures as specific error classes.
    Its HTTP layer uses Faraday with faraday-retry.
  DESCRIPTION
  spec.homepage = "https://github.com/jpechaves/steam_api"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.3"

  spec.metadata["homepage_uri"] = spec.homepage
  spec.metadata["changelog_uri"] = "#{spec.homepage}/blob/main/CHANGELOG.md"
  spec.metadata["bug_tracker_uri"] = "#{spec.homepage}/issues"
  spec.metadata["documentation_uri"] = "https://gemdocs.org/gems/steam_api_client/latest"
  # Require MFA for every `gem push` of this gem
  spec.metadata["rubygems_mfa_required"] = "true"
  spec.metadata["allowed_push_host"] = "https://rubygems.org"

  # Ship only the library code and its docs. Development files (bin/, tests,
  # Gemfile, tooling config) stay out of the packaged gem.
  spec.files = Dir.chdir(__dir__) do
    Dir["lib/**/*.rb", "docs/**/*.md", "LICENSE", "README.md", "CHANGELOG.md"]
  end
  spec.require_paths = ["lib"]

  # HTTP client with pluggable adapters (Net::HTTP by default) and middleware.
  # See [https://rubygems.org/gems/faraday]
  spec.add_dependency "faraday", "~> 2.0"
  spec.add_dependency "faraday-retry", "~> 2.4"
  spec.add_dependency "json", ">= 2.0", "< 4"

  # For more information and examples about making a new gem, check out our
  # guide at: https://bundler.io/guides/creating_gem.html
end
