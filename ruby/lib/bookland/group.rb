# frozen_string_literal: true

module Bookland
  # A registration group in a range snapshot, such as "979", "8" and
  # "United States".
  # @rbs skip
  Group = Data.define(:prefix, :group, :name)
end
