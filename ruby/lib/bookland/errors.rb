# frozen_string_literal: true

module Bookland
  class Error < StandardError; end

  # The input is not shaped like an ISBN-10 or a 978/979 ISBN-13.
  class InvalidISBN < Error; end

  # The input is shaped like an ISBN but lies outside the ranges the
  # International ISBN Agency has assigned, so it is not an ISBN. 979-0 ISMNs
  # for printed music are the common case.
  class UnassignedISBN < Error; end

  # The input is in an assigned range, but its final character does not match
  # the expected check digit.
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
