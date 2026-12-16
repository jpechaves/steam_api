# frozen_string_literal: true

require "open3"
require "rbconfig"
require "rubygems/package"

# Builds the gem, installs it with its runtime dependencies into a temporary
# GEM_HOME and loads it from there, outside the checkout and without Bundler,
# so the checkout's lib/ can't hide a file missing from the package.
class PackageCheck
  class Error < StandardError; end

  GEM_NAME = "steam_api_client"
  DOCS = %w[CHANGELOG.md LICENSE README.md docs/USAGE.md].freeze
  SHIPPED = %r{\A(?:lib/|docs/|(?:CHANGELOG\.md|LICENSE|README\.md)\z)}
  # Variables that would let Bundler or the checkout into the child processes
  CLEAN_ENV = %w[BUNDLE_GEMFILE RUBYGEMS_GEMDEPS RUBYLIB RUBYOPT].to_h { |name| [name, nil] }.freeze
  GEM_COMMAND = [RbConfig.ruby, File.join(RbConfig::CONFIG["bindir"], "gem")].freeze

  # Runs against the installed gem; its arguments are the GEM_HOME and the version
  SMOKE_TEST = <<~'RUBY'
    gem_home, version = ARGV
    require "steam_api_client"

    main_file = $LOADED_FEATURES.find { |path| path.end_with?("/steam_api_client.rb") }
    abort "Loaded #{main_file}, not the installed gem" unless main_file.start_with?("#{gem_home}/gems/")

    loaded = SteamApiClient::VERSION
    abort "SteamApiClient::VERSION is #{loaded}, the package is #{version}" unless loaded == version

    client = SteamApiClient::Client.new(api_token: "test")
    names = SteamApiClient::Endpoints::ALL.keys
    abort "There are no endpoints" if names.empty?

    broken = names.reject { |name| client.public_send(name).is_a?(SteamApiClient::Requestor) }
    abort "Endpoints that don't load: #{broken.join(", ")}" if broken.any?

    puts "version #{loaded}, #{names.size} endpoints"
  RUBY

  # @param root [String] the checkout to package
  # @param workdir [String] an empty directory outside the checkout, for the package and the GEM_HOME
  def initialize(root:, workdir:)
    @root = File.realpath(root)
    @workdir = File.realpath(workdir)
    @gem_file = File.join(@workdir, "#{GEM_NAME}.gem")
    @gem_home = File.join(@workdir, "gem_home")
  end

  # @return [String] what was loaded, e.g. "version 1.2.0, 20 endpoints"
  # @raise [PackageCheck::Error] on the first check that fails
  def call
    build
    package = Gem::Package.new(@gem_file)
    check_files(package.contents)
    install
    load_installed(package.spec.version.to_s)
  end

  private

  # `gem build` exits 0 with warnings, which it prints to stderr
  def build
    _, warnings = run("gem build", *GEM_COMMAND, "build", "#{GEM_NAME}.gemspec", "--norc", "--output", @gem_file, chdir: @root)
    raise Error, "gem build printed warnings:\n#{warnings}" unless warnings.strip.empty?
  end

  # The expected files are listed here, not read from the gemspec, whose globs are what's checked
  def check_files(packaged)
    missing = (DOCS | files_in("lib") | files_in("docs")) - packaged
    raise Error, "Files missing from the package: #{missing.sort.join(", ")}" if missing.any?

    unexpected = packaged.grep_v(SHIPPED)
    raise Error, "Files that shouldn't be in the package: #{unexpected.sort.join(", ")}" if unexpected.any?
  end

  def files_in(directory)
    Dir.glob("#{directory}/**/*", base: @root).select { |path| File.file?(File.join(@root, path)) }
  end

  def install
    run("gem install", *GEM_COMMAND, "install", @gem_file, "--norc", "--no-document", "--no-user-install",
      "--install-dir", @gem_home, chdir: @workdir)
  end

  def load_installed(version)
    summary, = run("Loading the installed gem", RbConfig.ruby, "-e", SMOKE_TEST, @gem_home, version, chdir: @workdir)
    # e.g. the gem called `exit` while loading
    raise Error, "Loading the installed gem stopped before the end" if summary.strip.empty?

    summary.strip
  end

  # @return [Array(String, String)] stdout and stderr
  def run(step, *command, chdir:)
    env = CLEAN_ENV.merge("GEM_HOME" => @gem_home, "GEM_PATH" => @gem_home)
    stdout, stderr, status = Open3.capture3(env, *command, chdir: chdir)
    raise Error, "#{step} failed:\n#{stdout}#{stderr}" unless status.success?

    [stdout, stderr]
  end
end
