require "test_helper"
require "fileutils"
require "open3"
require "rbconfig"
require "tmpdir"

class ScriptCliTest < SteamApiClient::Test
  BIN = File.expand_path("../../bin", __dir__)

  def run_script(name, *args)
    Open3.capture3(RbConfig.ruby, File.join(BIN, name), *args)
  end

  def combined(stdout, stderr) = "#{stdout}\n#{stderr}"

  def assert_usage_without_backtrace(stdout, stderr)
    output = combined(stdout, stderr)
    assert_includes output, "Usage:"
    refute_match(/\.rb:\d+:in /, output)
  end

  def test_release_notes_help_prints_usage_and_exits_zero
    stdout, stderr, status = run_script("release_notes", "--help")

    assert_predicate status, :success?
    assert_includes combined(stdout, stderr), "Usage:"
  end

  def test_release_notes_rejects_options_before_the_tag_without_a_backtrace
    stdout, stderr, status = run_script("release_notes", "--repo", "owner/repo", "v1.0.0")

    refute_predicate status, :success?
    assert_usage_without_backtrace(stdout, stderr)
  end

  def test_release_notes_rejects_extra_arguments_without_a_backtrace
    stdout, stderr, status = run_script("release_notes", "v1.0.0", "--repo", "owner/repo", "--notes-file", "notes.md", "extra")

    refute_predicate status, :success?
    assert_usage_without_backtrace(stdout, stderr)
  end

  def test_release_notes_writes_notes_with_options_before_the_tag
    Dir.mktmpdir do |dir|
      changelog = File.join(dir, "CHANGELOG.md")
      notes = File.join(dir, "notes.md")
      File.write(changelog, <<~MARKDOWN)
        # Changelog

        ## [1.0.0] - 2026-10-24

        ### Added

        - A thing (#1).
      MARKDOWN

      stdout, stderr, status = run_script(
        "release_notes", "--repo", "owner/repo", "--notes-file", notes, "--changelog", changelog, "v1.0.0"
      )

      assert_predicate status, :success?, stderr
      assert_equal "### Added\n\n- A thing (#1).\n", File.read(notes)
      assert_includes stdout, "previous_tag="
    end
  end

  def test_check_package_help_prints_usage_and_exits_zero
    stdout, stderr, status = run_script("check_package", "--help")

    assert_predicate status, :success?
    assert_includes combined(stdout, stderr), "Usage:"
  end

  def test_check_package_rejects_arguments_without_a_backtrace
    stdout, stderr, status = run_script("check_package", "--bogus")

    refute_predicate status, :success?
    assert_usage_without_backtrace(stdout, stderr)
  end

  def test_check_ruby_advisories_rejects_unknown_options_without_a_backtrace
    stdout, stderr, status = run_script("check_ruby_advisories", "--bogus")

    refute_predicate status, :success?
    assert_usage_without_backtrace(stdout, stderr)
  end

  def test_check_ruby_advisories_rejects_an_invalid_version_without_a_backtrace
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p(File.join(dir, "rubies", "ruby"))
      File.write(File.join(dir, "rubies", "ruby", "CVE-2025-0001.yml"), <<~YAML)
        ---
        title: A test advisory
        url: https://example.com/advisory
        patched_versions:
          - ">= 3.3.14"
      YAML

      stdout, stderr, status = run_script("check_ruby_advisories", "bogus", "--db", dir)

      refute_predicate status, :success?
      output = combined(stdout, stderr)
      assert_includes output, "Invalid Ruby version: \"bogus\""
      refute_match(/\.rb:\d+:in /, output)
    end
  end
end
