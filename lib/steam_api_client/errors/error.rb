# frozen_string_literal: true

module SteamApiClient
  # The errors a call to Steam can raise
  module Errors
    # The parent of every error the gem defines, to rescue them all at once.
    # Invalid arguments raise Ruby's ArgumentError instead.
    class Error < ::StandardError; end
  end
end
