require "test_helper"
require_relative "../../bin/_release_notes"

class ReleaseNotesTest < SteamApiClient::Test
  CHANGELOG = <<~MARKDOWN
    # Changelog

    ## [Unreleased]

    ### Added

    - Something not released yet (#9).

    ## [1.0.0] - 2026-10-24

    ### Added

    - [docs/USAGE.md](docs/USAGE.md), with [Steam's terms](https://steamcommunity.com/dev/apiterms) (#3).

    ## [0.11.0] - 2026-10-23 [YANKED]

    > Yanked: use 1.0.0.

    ## [0.10.0] - 2026-10-23

    ### Changed

    - Faraday (#2).

    [Unreleased]: https://github.com/owner/repo/compare/v1.0.0...HEAD
    [1.0.0]: https://github.com/owner/repo/compare/v0.10.0...v1.0.0
    [0.10.0]: https://github.com/owner/repo/compare/v0.9.1...v0.10.0
  MARKDOWN

  def notes_for(tag) = ReleaseNotes.call(changelog: CHANGELOG, tag: tag, repo: "owner/repo")

  def test_returns_the_versions_section_without_the_heading_or_other_sections
    notes = notes_for("v1.0.0").notes

    assert notes.start_with?("### Added\n\n- ")
    ["## [", "Something not released yet", "Yanked"].each { |text| refute_includes notes, text }
  end

  def test_links_repository_files_at_the_tag_and_leaves_absolute_links_alone
    notes = notes_for("v1.0.0").notes

    assert_includes notes, "[docs/USAGE.md](https://github.com/owner/repo/blob/v1.0.0/docs/USAGE.md)"
    assert_includes notes, "[Steam's terms](https://steamcommunity.com/dev/apiterms)"
  end

  def test_starts_the_generated_notes_from_the_previous_release_skipping_yanked_versions
    assert_equal "v0.10.0", notes_for("v1.0.0").previous_tag
  end

  def test_the_oldest_version_has_no_previous_tag_and_leaves_out_the_compare_links
    result = notes_for("v0.10.0")

    assert_nil result.previous_tag
    assert_equal "### Changed\n\n- Faraday (#2).", result.notes
  end

  def test_raises_for_a_yanked_version
    error = assert_raises(ReleaseNotes::Error) { notes_for("v0.11.0") }
    assert_match(/v0.11.0 was yanked/, error.message)
  end

  def test_raises_for_a_version_without_a_section
    error = assert_raises(ReleaseNotes::Error) { notes_for("v2.0.0") }
    assert_match(/no "## \[2.0.0\]" section/, error.message)
  end
end
