# frozen_string_literal: true

require_relative "bookland/version"
require_relative "bookland/errors"
require_relative "bookland/ranges"
require_relative "bookland/isbn"

module Bookland
  def self.parse(input, ranges: Ranges.default)
    ISBN.parse(input, ranges: ranges)
  end
end
