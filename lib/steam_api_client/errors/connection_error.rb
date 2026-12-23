# frozen_string_literal: true

require_relative "error"

module SteamApiClient
  module Errors
    # Raised when Steam can't be reached at all (DNS failure, refused connection,
    # TLS error), so there is no HTTP response. The adapter's error is #cause
    # (a redacted copy when it shows the API token).
    class ConnectionError < Error; end
  end
end
