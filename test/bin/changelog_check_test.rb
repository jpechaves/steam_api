require "test_helper"
require_relative "../../bin/_changelog_check"

class ChangelogCheckTest < SteamApiClient::Test
  def check(changed_files, labels: []) = ChangelogCheck.call(changed_files: changed_files, labels: labels)

  LIB_CHANGE = ["lib/steam_api_client/request.rb", "test/steam_api_client/request_test.rb"].freeze

  def test_fails_when_lib_changes_without_a_changelog_entry_and_explains_how_to_fix_or_skip_it
    result = check(LIB_CHANGE)

    refute_predicate result, :ok?
    ["lib/steam_api_client/request.rb", "## [Unreleased]", "skip-changelog"].each { |text| assert_includes result.message, text }
  end

  def test_passes_when_the_pr_has_the_skip_changelog_label
    assert_predicate check(LIB_CHANGE, labels: ["enhancement", "skip-changelog"]), :ok?
  end

  def test_fails_when_the_gemspec_changes_without_a_changelog_entry
    refute_predicate check(["steam_api_client.gemspec"]), :ok?
  end

  def test_passes_when_lib_changes_together_with_the_changelog
    assert_predicate check(["lib/steam_api_client/request.rb", "CHANGELOG.md"]), :ok?
  end

  def test_passes_without_a_changelog_entry_when_only_internal_files_change
    result = check(["bin/release", ".github/workflows/ci.yml", "test/test_helper.rb", "README.md", "CLAUDE.md"])

    assert_predicate result, :ok?
    assert_includes result.message, "No user-visible files changed"
  end
end
