require "test_helper"

class GemspecTest < SteamApiClient::Test
  GEMSPEC = Gem::Specification.load(File.expand_path("../../steam_api_client.gemspec", __dir__))

  def test_packages_only_the_library_code_and_its_docs
    refute_empty GEMSPEC.files
    GEMSPEC.files.each { |file| assert_match %r{\A(?:lib/.+\.rb|docs/.+\.md|LICENSE|README\.md|CHANGELOG\.md)\z}, file }
  end

  def test_includes_the_entry_point_the_version_file_and_the_docs
    expected = %w[lib/steam_api_client.rb lib/steam_api_client/version.rb LICENSE README.md CHANGELOG.md docs/USAGE.md]

    assert_empty expected - GEMSPEC.files
  end

  def test_points_the_homepage_to_the_github_repository
    assert_equal "https://github.com/jpechaves/steam_api", GEMSPEC.homepage
    assert_equal GEMSPEC.homepage, GEMSPEC.metadata["homepage_uri"]
    refute GEMSPEC.metadata.key?("source_code_uri"), "homepage_uri already links the repository"
  end

  def test_links_the_source_changelog_bug_tracker_and_documentation_on_rubygems
    expected = {
      "changelog_uri" => "https://github.com/jpechaves/steam_api/blob/main/CHANGELOG.md",
      "bug_tracker_uri" => "https://github.com/jpechaves/steam_api/issues",
      "documentation_uri" => "https://gemdocs.org/gems/steam_api_client/latest"
    }

    assert_equal expected, GEMSPEC.metadata.slice(*expected.keys)
  end

  def test_has_a_description_besides_the_summary
    assert_kind_of String, GEMSPEC.description
    assert_operator GEMSPEC.description.length, :>, GEMSPEC.summary.length
    assert_includes GEMSPEC.description, "faraday-retry"
  end

  def test_describes_every_group_of_endpoints
    [
      "player summaries", "friends", "levels", "badges", "bans", "owned", "achievements", "stats", "wishlists", "followed games",
      "vanity URLs", "app list", "news", "schemas", "global achievements", "current players",
      "app and package details", "DLC", "store search", "featured"
    ].each { |topic| assert_includes GEMSPEC.description, topic }
  end

  def test_allows_pushes_to_rubygems_only
    assert_equal "https://rubygems.org", GEMSPEC.metadata["allowed_push_host"]
  end

  def test_requires_a_maintained_ruby
    assert_equal Gem::Requirement.new(">= 3.3"), GEMSPEC.required_ruby_version
  end

  def test_allows_compatible_updates_of_its_runtime_dependencies
    requirements = GEMSPEC.runtime_dependencies.to_h { |dependency| [dependency.name, dependency.requirement.to_s] }

    assert_equal({"faraday" => "~> 2.0", "faraday-retry" => "~> 2.4", "json" => ">= 2.0, < 4"}, requirements)
  end

  def test_ships_no_executables
    assert_empty GEMSPEC.executables
  end
end
