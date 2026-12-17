# frozen_string_literal: true

require_relative "bookland/version"
require_relative "bookland/errors"
require_relative "bookland/group"
require_relative "bookland/ranges"
require_relative "bookland/isbn"

module Bookland
  #: (String input, ?ranges: Ranges) -> ISBN
  def self.parse(input, ranges: Ranges.default)
    ISBN.parse(input, ranges: ranges)
  end
end
