require "test_helper"
require "tmpdir"
require_relative "../../bin/_ruby_advisories"

class RubyAdvisoriesTest < SteamApiClient::Test
  def setup
    @database = Dir.mktmpdir
    write_advisory("GHSA-3p8q-wmhx-vm2w", <<~YAML)
      ---
      engine: ruby
      ghsa: 3p8q-wmhx-vm2w
      url: https://github.com/ruby/ruby/security/advisories/GHSA-3p8q-wmhx-vm2w
      title: Heap buffer overflow in regular expression compilation
      date: 2026-11-18
      patched_versions:
        - "~> 3.3.14"
        - "~> 3.4.13"
        - ">= 4.0.10"
    YAML
    write_advisory("CVE-2025-24294", <<~YAML)
      ---
      engine: ruby
      cve: 2025-24294
      url: https://www.ruby-lang.org/en/news/2025/07/08/dos-resolv-cve-2025-24294/
      title: Possible Denial of Service in resolv gem
      date: 2025-07-08
      unaffected_versions:
        - "< 3.2.0"
      patched_versions:
        - ">= 3.2.9, < 3.3"
        - ">= 3.3.9"
    YAML
  end

  def teardown
    FileUtils.remove_entry(@database)
    super
  end

  def write_advisory(id, yaml)
    directory = File.join(@database, "rubies", "ruby")
    FileUtils.mkdir_p(directory)
    File.write(File.join(directory, "#{id}.yml"), yaml)
  end

  def advisories = RubyAdvisories.load(@database)

  def affecting(version) = RubyAdvisories.affecting(version, advisories).map(&:id)

  def test_loads_every_advisory_named_after_its_file
    loaded = advisories

    assert_equal %w[CVE-2025-24294 GHSA-3p8q-wmhx-vm2w], loaded.map(&:id)
    assert_equal "GHSA-3p8q-wmhx-vm2w: Heap buffer overflow in regular expression compilation " \
      "(patched: ~> 3.3.14 | ~> 3.4.13 | >= 4.0.10) https://github.com/ruby/ruby/security/advisories/GHSA-3p8q-wmhx-vm2w",
      loaded.last.to_s
  end

  def test_returns_the_advisories_affecting_a_version
    assert_equal %w[CVE-2025-24294 GHSA-3p8q-wmhx-vm2w], affecting("3.3.4")
    assert_equal %w[GHSA-3p8q-wmhx-vm2w], affecting("3.3.13")
    assert_equal %w[GHSA-3p8q-wmhx-vm2w], affecting("4.0.9")
  end

  def test_leaves_out_patched_versions_unaffected_versions_and_comma_separated_ranges
    %w[3.3.14 3.4.13 4.0.10].each { |version| assert_empty affecting(version), version }
    assert_equal %w[GHSA-3p8q-wmhx-vm2w], affecting("3.2.9")
    assert_equal %w[GHSA-3p8q-wmhx-vm2w], affecting("3.1.0")
  end

  def test_raises_when_the_database_has_no_ruby_advisories
    error = assert_raises(ArgumentError) { RubyAdvisories.load(File.join(@database, "missing")) }
    assert_match(/No Ruby advisories in .*bundler-audit update/, error.message)
  end

  def test_rejects_an_invalid_version_with_a_clear_message
    error = assert_raises(ArgumentError) { affecting("bogus") }

    assert_equal 'Invalid Ruby version: "bogus"', error.message
  end
end
