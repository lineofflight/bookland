defmodule Bookland.ISBN do
  @moduledoc """
  Immutable structural segments and metadata decoded from a valid ISBN.

  `isbn10` is `nil` for `979` ISBNs and `language` is `nil` for multilingual registration
  groups.
  """

  @enforce_keys [
    :isbn13,
    :hyphenated,
    :prefix,
    :group,
    :group_name,
    :registrant,
    :publication,
    :check_digit
  ]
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
    :language
  ]

  @type t :: %__MODULE__{
          isbn13: String.t(),
          isbn10: String.t() | nil,
          hyphenated: String.t(),
          prefix: String.t(),
          group: String.t(),
          group_name: String.t(),
          registrant: String.t(),
          publication: String.t(),
          check_digit: String.t(),
          language: String.t() | nil
        }

  defimpl String.Chars do
    def to_string(%Bookland.ISBN{isbn13: isbn13}), do: isbn13
  end
end
