# frozen_string_literal: true

module Bookland
  class Error < StandardError; end

  class InvalidISBN < Error; end

  class InvalidCheckDigit < Error
    attr_reader :given, :corrected, :isbn13

    def initialize(message = nil, given:, corrected:, isbn13:)
      @given = -String(given)
      @corrected = -String(corrected)
      @isbn13 = -String(isbn13)
      super(message || "invalid check digit for #{@given} (expected #{@corrected})")
    end
  end
end
