# frozen_string_literal: true

require "test_helper"

# Guards the invariant that every lib file freezes its string literals.
class LibFilesTest < SteamApiClient::Test
  COMMENT = "# frozen_string_literal: true\n"

  def test_every_lib_file_enables_frozen_string_literals
    files = Dir[File.expand_path("../lib/**/*.rb", __dir__)]
    refute_empty files

    missing = files.reject { |file| File.read(file).start_with?(COMMENT) }
    assert_empty missing, "missing the frozen_string_literal comment: #{missing.join(", ")}"
  end
end
