# frozen_string_literal: true

# Plans the setup steps: warns on a Ruby mismatch and pins the Bundler from
# Gemfile.lock's BUNDLED WITH section, so setup uses the version the lock was
# generated with.
module Setup
  Plan = Struct.new(:warning, :install, :check, :install_bundle, keyword_init: true)

  module_function

  # @param root [String] project root
  # @param current_ruby [String] the running Ruby version
  # @param has_bundle [Boolean] whether a bundle executable is on PATH
  # @param bundler_installed [Proc] (version) -> Boolean
  # @return [Setup::Plan]
  def plan(root:, current_ruby:, has_bundle:, bundler_installed:)
    expected_ruby = ruby_version(File.join(root, ".ruby-version"))
    bundler = bundler_version(File.join(root, "Gemfile.lock"))
    install = install_command(bundler) unless has_bundle && (bundler.nil? || bundler_installed.call(bundler))

    Plan.new(
      warning: ruby_warning(current_ruby, expected_ruby),
      install: install,
      check: bundle_command(bundler, "check"),
      install_bundle: bundle_command(bundler, "install")
    )
  end

  def ruby_version(path)
    File.read(path).strip if File.exist?(path)
  end

  def ruby_warning(current, expected)
    return if expected.nil? || expected.empty? || current == expected

    "⚠️ Ruby #{current} does not match .ruby-version (#{expected})"
  end

  def bundler_version(lockfile)
    return unless File.exist?(lockfile)

    File.read(lockfile)[/^BUNDLED WITH\s*\n\s*(\S+)/, 1]
  end

  def install_command(bundler)
    command = ["gem", "install", "bundler"]
    command += ["-v", bundler] if bundler
    command
  end

  def bundle_command(bundler, task)
    command = ["bundle"]
    command << "_#{bundler}_" if bundler
    command << task
  end
end
