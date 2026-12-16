require "test_helper"
require "fileutils"
require "tmpdir"
require_relative "../../bin/_package_check"

# Packages a small stand-in gem without dependencies, so nothing is downloaded
class PackageCheckTest < SteamApiClient::Test
  FILES = {
    "lib/steam_api_client.rb" => <<~RUBY,
      require_relative "steam_api_client/version"
      require_relative "steam_api_client/models/game"
      module SteamApiClient
        Requestor = Class.new
        module Endpoints
          ALL = {games: 1, friends: 2}
        end
        class Client
          def initialize(api_token:) = nil
          def games = Requestor.new
          def friends = Requestor.new
        end
      end
    RUBY
    "lib/steam_api_client/version.rb" => "module SteamApiClient\n  VERSION = \"1.2.3\"\nend\n",
    "lib/steam_api_client/models/game.rb" => "module SteamApiClient\n  Game = Class.new\nend\n",
    "docs/USAGE.md" => "usage",
    "README.md" => "readme",
    "CHANGELOG.md" => "changelog",
    "LICENSE" => "license",
    "bin/tool" => "tool",
    "steam_api_client.gemspec" => <<~RUBY
      Gem::Specification.new do |spec|
        spec.name = "steam_api_client"
        spec.version = "1.2.3"
        spec.authors = ["Test"]
        spec.summary = "A test gem"
        spec.description = "A gem to test the package check"
        spec.homepage = "https://example.com"
        spec.license = "MIT"
        spec.required_ruby_version = ">= 3.3"
        spec.files = Dir["lib/**/*.rb", "docs/**/*.md", "LICENSE", "README.md", "CHANGELOG.md"]
      end
    RUBY
  }.freeze

  def setup
    @directory = Dir.mktmpdir
    @root = File.join(@directory, "checkout")
    @workdir = File.join(@directory, "work")
    FileUtils.mkdir_p(@workdir)
    FILES.each { |path, content| write(path, content) }
  end

  def teardown
    FileUtils.remove_entry(@directory)
    super
  end

  def write(path, content)
    file = File.join(@root, path)
    FileUtils.mkdir_p(File.dirname(file))
    File.write(file, content)
  end

  def replace(path, old, new)
    content = File.read(File.join(@root, path))
    assert_includes content, old
    write(path, content.sub(old, new))
  end

  def check = PackageCheck.new(root: @root, workdir: @workdir).call

  def assert_check_fails(*messages)
    error = assert_raises(PackageCheck::Error) { check }
    messages.each { |message| assert_includes error.message, message }
  end

  def test_installs_and_loads_a_complete_package_without_writing_to_the_checkout
    assert_equal "version 1.2.3, 2 endpoints", check
    assert_path_exists File.join(@workdir, "gem_home/gems/steam_api_client-1.2.3/docs/USAGE.md")
    assert_equal FILES.keys.sort, Dir.glob("**/*", base: @root).select { |path| File.file?(File.join(@root, path)) }.sort
  end

  def test_fails_when_the_glob_misses_a_lib_subfolder
    replace("steam_api_client.gemspec", "lib/**/*.rb", "lib/{*,*/*}.rb")

    assert_check_fails "missing from the package: lib/steam_api_client/models/game.rb"
  end

  def test_fails_when_the_glob_misses_the_docs
    replace("steam_api_client.gemspec", "docs/**/*.md", "doc/**/*.md")

    assert_check_fails "missing from the package: docs/USAGE.md"
  end

  def test_fails_when_a_required_doc_is_gone_from_the_checkout_too
    FileUtils.rm(File.join(@root, "LICENSE"))

    assert_check_fails "missing from the package: LICENSE"
  end

  def test_fails_when_the_glob_ships_development_files
    replace("steam_api_client.gemspec", '"LICENSE"', '"LICENSE", "bin/*"')

    assert_check_fails "shouldn't be in the package: bin/tool"
  end

  def test_fails_on_a_build_warning
    replace("steam_api_client.gemspec", "  spec.license = \"MIT\"\n", "")

    assert_check_fails "gem build printed warnings", "licenses is empty"
  end

  def test_fails_when_the_build_fails
    replace("steam_api_client.gemspec", "Dir[", "[\"gone.rb\"] + Dir[")

    assert_check_fails "gem build failed", "gone.rb"
  end

  def test_fails_when_the_gem_requires_a_file_that_does_not_exist
    FileUtils.rm_r(File.join(@root, "lib/steam_api_client/models"))

    assert_check_fails "Loading the installed gem failed", "steam_api_client/models/game"
  end

  # webmock is in this test's bundle, but the gemspec doesn't declare it
  def test_fails_when_the_gem_requires_an_undeclared_dependency
    replace("lib/steam_api_client.rb", "require_relative", "require \"webmock\"\nrequire_relative")

    assert_check_fails "Loading the installed gem failed", "webmock"
  end

  def test_fails_when_the_loaded_version_is_not_the_packaged_one
    replace("steam_api_client.gemspec", "1.2.3", "1.2.4")

    assert_check_fails "SteamApiClient::VERSION is 1.2.3, the package is 1.2.4"
  end

  def test_fails_when_an_endpoint_does_not_load
    replace("lib/steam_api_client.rb", "def friends = Requestor.new", "def friends = nil")

    assert_check_fails "Endpoints that don't load: friends"
  end

  def test_fails_when_there_are_no_endpoints
    replace("lib/steam_api_client.rb", "{games: 1, friends: 2}", "{}")

    assert_check_fails "There are no endpoints"
  end

  def test_fails_when_loading_the_gem_exits_early
    write("lib/steam_api_client/models/game.rb", "exit\n")

    assert_check_fails "stopped before the end"
  end
end
