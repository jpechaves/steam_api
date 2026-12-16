# frozen_string_literal: true

require "open3"
require "shellwords"

module ScriptHelpers
  def prefix_message(message) = "[ #{$PROGRAM_NAME} ] #{message}"

  # Prints a message with a specific prefix
  def print_message(message) = puts(prefix_message(message))

  def abort_with_message(message) = abort(prefix_message(message))

  # Executes a command without a shell and aborts if it fails
  def execute(command)
    abort_with_message("❌ Error: Command failed. Exiting...") unless succeed?(command)
  end

  # Runs a command without a shell and returns true when it exits successfully.
  # Accepts an argv Array, or a command String split with Shellwords.
  def succeed?(command)
    argv = command.is_a?(Array) ? command.map(&:to_s) : Shellwords.split(command)
    print_message(argv.join(" "))
    system(*argv)
    $?&.success? || false
  rescue Errno::ENOENT
    false
  end

  # Checks if a given executable is available
  def has_executable?(name)
    _, _, status = Open3.capture3("which", name.to_s)
    status.success?
  rescue Errno::ENOENT
    false
  end

  def finish
    print_message "🏁 Done."
    exit 0
  end

  def is_first_argument?(*options) = options.include?(ARGV[0])

  def no_arguments? = ARGV.empty?

  def has_arguments? = !no_arguments?
end
