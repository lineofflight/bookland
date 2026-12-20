defmodule Bookland.CheckDigitError do
  @moduledoc """
  Error returned or raised when an input in an assigned range has the wrong check digit.

  * `:given` - cleaned input as provided
  * `:corrected` - cleaned input in its original 10- or 13-character form with the right check digit
  * `:isbn13` - canonical 13-digit ISBN-13 with the right check digit
  """

  @enforce_keys [:given, :corrected, :isbn13]
  defexception [:given, :corrected, :isbn13]

  @type t :: %__MODULE__{
          given: String.t(),
          corrected: String.t(),
          isbn13: String.t()
        }

  @impl true
  def message(%__MODULE__{given: given, corrected: corrected})
      when is_binary(given) and is_binary(corrected) and byte_size(corrected) > 0 do
    expected = binary_part(corrected, byte_size(corrected) - 1, 1)
    "bad check digit: #{given} should end in #{expected}"
  end

  def message(_), do: "bad check digit"
end

defmodule Bookland.InvalidISBNError do
  @moduledoc """
  Exception raised by `Bookland.parse!/2` when an input is not shaped like an ISBN.
  """

  defexception [:input]

  @type t :: %__MODULE__{input: term()}

  @impl true
  def message(%__MODULE__{input: input}) when is_binary(input) do
    "not an ISBN: #{inspect(input)}"
  end

  def message(_), do: "not an ISBN"
end

defmodule Bookland.UnassignedISBNError do
  @moduledoc """
  Exception raised by `Bookland.parse!/2` when an input is shaped like an ISBN but lies
  outside the ranges the International ISBN Agency has assigned, so it is not an ISBN.
  `979-0` ISMNs for printed music are the common case.
  """

  defexception [:input]

  @type t :: %__MODULE__{input: term()}

  @impl true
  def message(%__MODULE__{input: input}) when is_binary(input) do
    "unassigned ISBN: #{inspect(input)}"
  end

  def message(_), do: "unassigned ISBN"
end

defmodule Bookland.RangesError do
  @moduledoc """
  Error returned or raised when a `ranges.json` payload cannot be decoded or fails validation.
  """

  @enforce_keys [:message]
  defexception [:message]

  @type t :: %__MODULE__{message: String.t()}
end
