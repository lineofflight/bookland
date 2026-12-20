defmodule Bookland.ISBN do
  @moduledoc """
  Immutable structural segments and metadata decoded from a valid ISBN.

  `assigned` is always `true`, since only an ISBN in an assigned range decodes. `isbn10` is
  `nil` for `979` ISBNs and `language` is `nil` for multilingual registration groups.
  """

  @enforce_keys [:isbn13, :hyphenated, :prefix, :check_digit, :assigned]
  defstruct [
    :isbn13,
    :isbn10,
    :hyphenated,
    :prefix,
    :group,
    :group_name,
    :registrant,
    :publication,
    :check_digit,
    :language,
    assigned: false
  ]

  @type t :: %__MODULE__{
          isbn13: String.t(),
          isbn10: String.t() | nil,
          hyphenated: String.t(),
          prefix: String.t(),
          group: String.t() | nil,
          group_name: String.t() | nil,
          registrant: String.t() | nil,
          publication: String.t() | nil,
          check_digit: String.t(),
          assigned: boolean(),
          language: String.t() | nil
        }

  defimpl String.Chars do
    def to_string(%Bookland.ISBN{isbn13: isbn13}), do: isbn13
  end
end
