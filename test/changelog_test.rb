require "test_helper"

# Guards CHANGELOG.md's structure: Keep a Changelog groups each version's
# entries under one heading per kind of change
class ChangelogTest < SteamApiClient::Test
  CHANGELOG = File.read(File.expand_path("../CHANGELOG.md", __dir__))
  VERSIONS = CHANGELOG.split(/^(?=## \[)/).grep(/\A## \[/)

  def test_has_version_sections
    names = VERSIONS.map { |section| section[/\A## \[([^\]]+)\]/, 1] }

    assert_empty %w[Unreleased 0.10.0 0.9.0] - names
  end

  def test_uses_each_heading_at_most_once_per_version
    VERSIONS.each do |section|
      version = section[/\A## \[([^\]]+)\]/, 1]
      headings = section.scan(/^### (.+)$/).flatten

      assert_empty headings.tally.select { |_, count| count > 1 }.keys, "repeated headings in [#{version}]"
    end
  end
end
