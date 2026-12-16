require "test_helper"
require "rbconfig"
require "tmpdir"
require_relative "../../bin/_release"
load File.expand_path("../../bin/release", __dir__)

class ReleaseTest < SteamApiClient::Test
  # Records every command and answers `capture` calls from a canned table
  class FakeShell
    attr_reader :commands

    def initialize(outputs, failures: {})
      @outputs = outputs
      @failures = failures
      @commands = []
    end

    def run(command)
      @commands << command
    end

    def capture(command)
      @commands << command
      raise Release::Error, "#{command} failed: #{@failures.fetch(command).strip}" if @failures.key?(command)

      @outputs.fetch(command) { "" }
    end
  end

  FakeRubyGems = Struct.new(:published) do
    def published?(*) = published
  end

  HEAD = "abc123"
  BUILD = "gem build steam_api_client.gemspec --output pkg/steam_api_client-1.2.3.gem"
  PUSH = "gem push pkg/steam_api_client-1.2.3.gem"
  TAG = "git tag -a v1.2.3 -m \"Release v1.2.3\""
  PUSH_TAG = "git push origin v1.2.3"
  CHANGELOG = "## [Unreleased]\n\n## [1.2.3] - 2026-10-23\n"
  GEM_SPEC = "---\n- lib/steam_api_client.rb\n- lib/steam_api_client/version.rb\n"
  TRACKED_FILES = "lib/steam_api_client.rb\nlib/steam_api_client/version.rb\n"
  GEM_SPEC_COMMAND = "gem specification pkg/steam_api_client-1.2.3.gem files"
  UNRELEASED_ENTRIES = "## [Unreleased]\n\n### Added\n\n- Something new (#200).\n\n## [1.2.3] - 2026-10-23\n"

  attr_reader :shell, :output

  def release(published: false, remote_tag: "", local_tag: "", status: "", changelog: CHANGELOG, answer: "y", dry_run: false,
    gem_spec: GEM_SPEC, tracked_files: TRACKED_FILES, failures: {})
    @shell = FakeShell.new({
      "git status --porcelain --untracked-files=all" => status,
      "git rev-parse HEAD" => "#{HEAD}\n",
      "git ls-remote --tags origin refs/tags/v1.2.3 refs/tags/v1.2.3^{}" => remote_tag,
      "git tag --list v1.2.3" => local_tag.empty? ? "" : "v1.2.3\n",
      "git rev-parse -q --verify refs/tags/v1.2.3^{commit}" => local_tag,
      GEM_SPEC_COMMAND => gem_spec,
      "git ls-files" => tracked_files
    }, failures: failures)
    @output = StringIO.new
    Release.new(
      shell: shell,
      rubygems: FakeRubyGems.new(published),
      version: -> { "1.2.3" },
      changelog: -> { changelog },
      confirm: ->(_question) { answer == "y" },
      dry_run: dry_run,
      out: output
    )
  end

  def assert_ran(*commands) = commands.each { |command| assert_includes shell.commands, command }

  def refute_ran(*commands) = commands.each { |command| refute_includes shell.commands, command }

  def test_updates_main_before_reading_the_version
    release.call

    assert_equal [
      "git status --porcelain --untracked-files=all",
      "git checkout main",
      "git pull --ff-only origin main"
    ], shell.commands.first(3)
  end

  def test_builds_pushes_the_gem_then_tags_and_pushes_the_tag_when_the_version_is_new
    assert_equal :released, release.call
    assert_ran BUILD, PUSH, TAG, PUSH_TAG
    assert_operator shell.commands.index(PUSH), :<, shell.commands.index(TAG)
  end

  def test_does_nothing_when_the_version_is_already_published_and_tagged
    assert_equal :already_released, release(published: true, remote_tag: "#{HEAD}\trefs/tags/v1.2.3\n").call
    refute_ran BUILD, PUSH, TAG, PUSH_TAG
    assert_includes output.string, "v1.2.3 is already released"
  end

  def test_does_nothing_when_the_version_is_released_and_main_has_moved_on_since
    released = release(published: true, remote_tag: "tagobj\trefs/tags/v1.2.3\nolder789\trefs/tags/v1.2.3^{}\n")

    assert_equal :already_released, released.call
    refute_ran BUILD, PUSH, TAG, PUSH_TAG
  end

  def test_only_tags_after_confirmation_when_the_version_is_published_but_not_tagged
    assert_equal :tagged, release(published: true).call
    assert_ran TAG, PUSH_TAG
    refute_ran BUILD, PUSH
  end

  def test_stops_without_tagging_when_the_tag_is_declined
    assert_equal :aborted, release(published: true, answer: "n").call
    refute_ran TAG, PUSH_TAG
  end

  def test_aborts_before_publishing_when_the_remote_annotated_tag_points_to_another_commit
    error = assert_raises(Release::Error) { release(remote_tag: "tagobj\trefs/tags/v1.2.3\nother456\trefs/tags/v1.2.3^{}\n").call }

    assert_match(/v1.2.3 already points to other456/, error.message)
    refute_ran BUILD, PUSH
  end

  def test_publishes_the_gem_without_retagging_when_the_tag_already_exists_on_origin_for_this_commit
    assert_equal :released, release(remote_tag: "#{HEAD}\trefs/tags/v1.2.3\n").call
    assert_ran BUILD, PUSH
    refute_ran TAG, PUSH_TAG
  end

  def test_pushes_the_existing_tag_when_it_exists_only_locally_on_this_commit
    release(local_tag: "#{HEAD}\n").call

    assert_ran PUSH_TAG
    refute_ran TAG
  end

  def test_aborts_before_touching_git_when_there_are_uncommitted_changes
    error = assert_raises(Release::Error) { release(status: " M lib/steam_api_client.rb\n").call }

    assert_match(/uncommitted changes/, error.message)
    refute_ran "git checkout main"
  end

  def test_aborts_before_touching_git_when_there_are_untracked_files
    error = assert_raises(Release::Error) { release(status: "?? lib/steam_api_client/untracked.rb\n").call }

    assert_match(/untracked files/, error.message)
    refute_ran "git checkout main"
  end

  def test_aborts_before_pushing_when_the_gem_contains_an_untracked_file
    error = assert_raises(Release::Error) do
      release(gem_spec: "#{GEM_SPEC}- lib/steam_api_client/untracked.rb\n").call
    end

    assert_includes error.message, "gem contains untracked files: lib/steam_api_client/untracked.rb"
    refute_ran PUSH, TAG, PUSH_TAG
  end

  def test_aborts_before_publishing_when_the_changelog_has_no_section_for_the_version
    error = assert_raises(Release::Error) { release(changelog: "## [Unreleased]\n\n## [1.2.2] - 2026-10-01\n").call }

    assert_match(/CHANGELOG.md has no "## \[1.2.3\]" section/, error.message)
    refute_ran BUILD, PUSH
  end

  def test_aborts_before_publishing_when_the_changelog_has_entries_under_unreleased
    error = assert_raises(Release::Error) { release(changelog: UNRELEASED_ENTRIES).call }

    assert_match(/entries under "## \[Unreleased\]".*aren't part of v1.2.3/, error.message)
    refute_ran BUILD, PUSH, TAG, PUSH_TAG
  end

  def test_aborts_before_tagging_with_unreleased_entries_when_the_version_is_published_but_not_tagged
    error = assert_raises(Release::Error) { release(changelog: UNRELEASED_ENTRIES, published: true).call }

    assert_match(/entries under "## \[Unreleased\]"/, error.message)
    refute_ran TAG, PUSH_TAG
  end

  def test_still_reports_a_released_version_as_released_with_unreleased_entries
    released = release(changelog: UNRELEASED_ENTRIES, published: true, remote_tag: "#{HEAD}\trefs/tags/v1.2.3\n")

    assert_equal :already_released, released.call
  end

  def test_releases_when_the_changelog_has_no_unreleased_section
    assert_equal :released, release(changelog: "## [1.2.3] - 2026-10-23\n\n### Fixed\n\n- A bug (#199).\n").call
  end

  def test_dry_run_reports_the_steps_without_building_pushing_or_tagging
    assert_equal :released, release(dry_run: true).call
    refute_ran BUILD, PUSH, TAG, PUSH_TAG
    [BUILD, PUSH, TAG, PUSH_TAG].each { |command| assert_includes output.string, "[dry run] #{command}" }
  end

  def test_dry_run_prints_the_checkout_and_pull_it_skips
    release(dry_run: true).call

    refute_ran "git checkout main", "git pull --ff-only origin main"
    assert_includes output.string, "[dry run] git checkout main"
    assert_includes output.string, "[dry run] git pull --ff-only origin main"
  end

  def test_dry_run_aborts_on_a_dirty_tree_like_a_real_run
    error = assert_raises(Release::Error) do
      release(status: " M lib/steam_api_client/version.rb\n", dry_run: true).call
    end

    assert_match(/uncommitted changes/, error.message)
    refute_ran BUILD, PUSH, TAG, PUSH_TAG
  end

  def test_dry_run_runs_only_read_only_commands
    release(dry_run: true).call

    mutating = shell.commands.grep(/\A(?:git checkout|git pull|git tag(?! --list)|git push|gem build|gem push|mkdir)/)
    assert_empty mutating
    assert_ran "git ls-remote --tags origin refs/tags/v1.2.3 refs/tags/v1.2.3^{}"
  end

  def test_dry_run_does_not_claim_the_version_was_released
    release(dry_run: true).call

    assert_includes output.string, "Dry run: v1.2.3 would be released."
    refute_includes output.string, "Released v1.2.3"
  end

  def test_aborts_when_git_status_fails
    error = assert_raises(Release::Error) do
      release(failures: {"git status --porcelain --untracked-files=all" => "fatal: not a git repository"}).call
    end

    assert_equal "git status --porcelain --untracked-files=all failed: fatal: not a git repository", error.message
    refute_ran "git checkout main"
  end

  def test_aborts_when_git_rev_parse_head_fails
    error = assert_raises(Release::Error) do
      release(published: true, failures: {"git rev-parse HEAD" => "fatal: bad revision"}).call
    end

    assert_equal "git rev-parse HEAD failed: fatal: bad revision", error.message
    refute_ran TAG, PUSH_TAG
  end

  def test_aborts_when_git_ls_remote_fails
    command = "git ls-remote --tags origin refs/tags/v1.2.3 refs/tags/v1.2.3^{}"
    error = assert_raises(Release::Error) do
      release(failures: {command => "fatal: unable to access 'https://github.com/': Could not resolve host"}).call
    end

    assert_equal "#{command} failed: fatal: unable to access 'https://github.com/': Could not resolve host", error.message
    refute_ran BUILD, PUSH
  end

  def test_shell_capture_returns_stdout_when_the_command_succeeds
    assert_equal "hello\n", Shell.new.capture(RbConfig.ruby, "-e", "puts 'hello'")
  end

  def test_shell_capture_raises_when_the_command_exits_non_zero
    error = assert_raises(Release::Error) do
      Shell.new.capture(RbConfig.ruby, "-e", "warn 'boom'; exit 3")
    end

    assert_includes error.message, "failed:"
    assert_includes error.message, "boom"
  end

  # A new version has no local tag; git rev-parse -q --verify exits 1 there.
  # The lookup must treat that as an empty tag and still tag the release.
  def test_missing_local_tag_with_the_real_shell_still_tags
    Dir.mktmpdir do |dir|
      Dir.chdir(dir) do
        system("git", "init", "-q", exception: true)
        system("git", "-c", "user.name=Test", "-c", "user.email=test@example.com", "commit", "-q", "--allow-empty", "-m", "init", exception: true)
        out = StringIO.new
        release = Release.new(
          shell: Shell.new,
          rubygems: FakeRubyGems.new(false),
          version: -> { "1.2.3" },
          changelog: -> { CHANGELOG },
          confirm: ->(_question) { true },
          dry_run: true,
          out: out
        )
        release.instance_variable_set(:@tag, "v1.2.3")
        release.send(:tag_release)

        assert_includes out.string, "[dry run] #{TAG}"
        assert_includes out.string, "[dry run] #{PUSH_TAG}"
      end
    end
  end
end
