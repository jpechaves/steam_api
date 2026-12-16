require "test_helper"
require "tmpdir"
require_relative "../../bin/_setup"

class SetupTest < SteamApiClient::Test
  def in_project(ruby: "3.3.14", bundler: "2.5.15")
    Dir.mktmpdir do |root|
      File.write(File.join(root, ".ruby-version"), "#{ruby}\n") if ruby
      File.write(File.join(root, "Gemfile.lock"), "GEM\n  specs:\n\nBUNDLED WITH\n   #{bundler}\n") if bundler
      yield root
    end
  end

  def plan(root, current_ruby: "3.3.14", has_bundle: true, installed: [])
    Setup.plan(
      root: root,
      current_ruby: current_ruby,
      has_bundle: has_bundle,
      bundler_installed: ->(version) { installed.include?(version) }
    )
  end

  def test_uses_the_bundler_pinned_in_the_lockfile
    in_project do |root|
      result = plan(root, installed: ["2.5.15"])

      assert_nil result.install
      assert_equal ["bundle", "_2.5.15_", "check"], result.check
      assert_equal ["bundle", "_2.5.15_", "install"], result.install_bundle
    end
  end

  def test_installs_the_pinned_bundler_when_bundle_is_missing
    in_project do |root|
      result = plan(root, has_bundle: false)

      assert_equal ["gem", "install", "bundler", "-v", "2.5.15"], result.install
    end
  end

  def test_installs_the_pinned_bundler_when_bundle_exists_but_the_version_is_missing
    in_project do |root|
      result = plan(root, installed: [])

      assert_equal ["gem", "install", "bundler", "-v", "2.5.15"], result.install
    end
  end

  def test_warns_when_the_running_ruby_does_not_match_the_version_file
    in_project do |root|
      result = plan(root, current_ruby: "4.0.6", installed: ["2.5.15"])

      assert_equal "⚠️ Ruby 4.0.6 does not match .ruby-version (3.3.14)", result.warning
    end
  end

  def test_does_not_warn_when_the_running_ruby_matches
    in_project do |root|
      assert_nil plan(root, installed: ["2.5.15"]).warning
    end
  end

  def test_falls_back_to_the_default_bundle_command_without_a_lockfile
    in_project(bundler: nil) do |root|
      result = plan(root, installed: [])

      assert_nil result.install
      assert_equal ["bundle", "check"], result.check
      assert_equal ["bundle", "install"], result.install_bundle
    end
  end

  def test_installs_the_default_bundler_when_bundle_is_missing_and_there_is_no_lockfile
    in_project(bundler: nil) do |root|
      result = plan(root, has_bundle: false)

      assert_equal ["gem", "install", "bundler"], result.install
    end
  end
end
