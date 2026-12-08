require "test_helper"
require "tmpdir"
require_relative "../../bin/_bump"

class BumpTest < SteamApiClient::Test
  CHANGELOG = <<~MD
    # Changelog

    ## [Unreleased]

    ### Fixed

    - Something users will notice (#1).

    ## [0.9.1] - 2026-10-23

    - Older entry.

    [Unreleased]: https://github.com/jpechaves/steam_api/compare/v0.9.1...HEAD
    [0.9.1]: https://github.com/jpechaves/steam_api/compare/v0.9.0...v0.9.1
  MD

  def test_next_version_bumps_patch_minor_and_major
    assert_equal "0.9.2", Bump.next_version("0.9.1", "patch")
    assert_equal "0.10.0", Bump.next_version("0.9.1", "minor")
    assert_equal "1.0.0", Bump.next_version("0.9.1", "major")
  end

  def test_next_version_rejects_unknown_levels
    error = assert_raises(Bump::Error) { Bump.next_version("0.9.1", "huge") }
    assert_match(/patch, minor or major/, error.message)
  end

  def test_version_file_replaces_the_version_constant
    source = %(module SteamApiClient\n  VERSION = "0.9.1"\nend\n)

    assert_equal %(module SteamApiClient\n  VERSION = "0.9.2"\nend\n), Bump.version_file(source, "0.9.2")
  end

  def test_lockfile_replaces_the_gems_own_entry_only
    lock = "PATH\n  remote: .\n  specs:\n    steam_api_client (0.9.1)\n      typhoeus (~> 1.4)\n\nDEPENDENCIES\n  steam_api_client!\n"

    assert_equal lock.sub("steam_api_client (0.9.1)", "steam_api_client (0.9.2)"), Bump.lockfile(lock, "0.9.1", "0.9.2")
  end

  def bumped(changelog = CHANGELOG) = Bump.changelog(changelog, from: "0.9.1", to: "0.9.2", date: "2026-11-01")

  def test_changelog_moves_the_unreleased_entries_under_the_new_version_and_keeps_an_empty_unreleased
    assert_includes bumped, <<~MD
      ## [Unreleased]

      ## [0.9.2] - 2026-11-01

      ### Fixed

      - Something users will notice (#1).

      ## [0.9.1] - 2026-10-23
    MD
  end

  def test_changelog_updates_the_compare_links
    assert bumped.end_with?(<<~MD)
      [Unreleased]: https://github.com/jpechaves/steam_api/compare/v0.9.2...HEAD
      [0.9.2]: https://github.com/jpechaves/steam_api/compare/v0.9.1...v0.9.2
      [0.9.1]: https://github.com/jpechaves/steam_api/compare/v0.9.0...v0.9.1
    MD
  end

  def test_changelog_refuses_to_bump_when_unreleased_is_empty
    error = assert_raises(Bump::Error) { bumped("## [Unreleased]\n\n## [0.9.1] - 2026-10-23\n\n- Older entry.\n") }
    assert_match(/nothing under \[Unreleased\]/, error.message)
  end

  # A temporary checkout with a version file, a lockfile and a CHANGELOG
  def in_project
    Dir.mktmpdir do |root|
      FileUtils.mkdir_p(File.join(root, "lib/steam_api_client"))
      File.write(File.join(root, "lib/steam_api_client/version.rb"), %(module SteamApiClient\n  VERSION = "0.9.1"\nend\n))
      File.write(File.join(root, "Gemfile.lock"), "  specs:\n    steam_api_client (0.9.1)\n")
      File.write(File.join(root, "CHANGELOG.md"), CHANGELOG)
      yield root
    end
  end

  def test_call_updates_the_version_lockfile_and_changelog_and_returns_the_new_version
    in_project do |root|
      output = StringIO.new

      assert_equal "0.10.0", Bump.call(level: "minor", root: root, date: "2026-11-01", out: output)
      assert_includes File.read(File.join(root, "lib/steam_api_client/version.rb")), %(VERSION = "0.10.0")
      assert_includes File.read(File.join(root, "Gemfile.lock")), "steam_api_client (0.10.0)"
      assert_includes File.read(File.join(root, "CHANGELOG.md")), "## [0.10.0] - 2026-11-01"
      assert_includes output.string, "0.9.1 → 0.10.0"
      assert_includes output.string, "bin/release"
    end
  end

  def test_call_writes_nothing_when_the_changelog_cannot_be_bumped
    in_project do |root|
      File.write(File.join(root, "CHANGELOG.md"), "## [Unreleased]\n\n## [0.9.1] - 2026-10-23\n")

      assert_raises(Bump::Error) { Bump.call(level: "patch", root: root, date: "2026-11-01", out: StringIO.new) }
      assert_includes File.read(File.join(root, "lib/steam_api_client/version.rb")), %(VERSION = "0.9.1")
    end
  end
end
