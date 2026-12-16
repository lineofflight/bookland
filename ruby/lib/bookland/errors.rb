# frozen_string_literal: true

module Bookland
  class Error < StandardError; end

  class InvalidISBN < Error; end

  class InvalidCheckDigit < Error
    # @rbs @given: String
    # @rbs @corrected: String
    # @rbs @isbn13: String

    attr_reader :given, :corrected, :isbn13 #: String

    #: (?String? message, given: String, corrected: String, isbn13: String) -> void
    def initialize(message = nil, given:, corrected:, isbn13:)
      @given = -String(given)
      @corrected = -String(corrected)
      @isbn13 = -String(isbn13)
      super(message || "invalid check digit for #{@given} (expected #{@corrected})")
    end
  end
end
