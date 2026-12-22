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

  def test_console_loads_the_bundled_gems_from_any_directory
    Dir.mktmpdir do |dir|
      # A HOME of its own, so IRB doesn't touch the developer's history
      env = {"HOME" => dir, "IRBRC" => File::NULL}
      input = 'puts ["bundled:", Bundler.default_gemfile, SteamApiClient::VERSION].join(" ")'
      stdout, stderr, status = Bundler.with_unbundled_env do
        Open3.capture3(env, RbConfig.ruby, File.join(BIN, "console"), stdin_data: "#{input}\nexit\n", chdir: dir)
      end

      assert_predicate status, :success?, stderr
      assert_includes stdout, "bundled: #{File.expand_path("../Gemfile", BIN)} #{SteamApiClient::VERSION}"
    end
  end

  # A copy of bin/lint next to a standardrb that only says where it runs
  def test_lint_checks_the_project_from_any_directory
    Dir.mktmpdir do |project|
      bin = File.join(File.realpath(project), "bin")
      FileUtils.mkdir_p(bin)
      FileUtils.cp(%w[lint _script_helpers.rb].map { |name| File.join(BIN, name) }, bin)
      File.write(File.join(bin, "standardrb"), %(#!/bin/sh\necho "standardrb $1 in $(pwd -P)"\n), perm: 0o755)

      stdout, stderr, status = Open3.capture3(RbConfig.ruby, File.join(bin, "lint"), chdir: Dir.tmpdir)

      assert_predicate status, :success?, combined(stdout, stderr)
      assert_includes stdout, "standardrb --no-fix in #{File.dirname(bin)}"
    end
  end

  ["", " ", nil, "[]"].each do |labels|
    define_method(:"test_check_changelog_reads_the_pr_labels_#{labels.inspect}_as_none") do
      stdout, stderr, status = Open3.capture3({"PR_LABELS" => labels}, RbConfig.ruby, File.join(BIN, "check_changelog"), "HEAD", chdir: File.dirname(BIN))

      assert_predicate status, :success?, stderr
      assert_includes stdout, "No user-visible files changed"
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
