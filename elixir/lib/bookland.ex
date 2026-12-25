defmodule Bookland do
  @moduledoc """
  Validate, convert, and hyphenate ISBNs offline, using the official ISBN ranges.

  Bookland handles pure ISBN operations: cleaning, check digits, validation,
  parsing, ISBN-10/ISBN-13 conversion, range-based hyphenation, structural
  decoding, and registration-group language inference.

  A number is valid only when it has the right check digit and falls in a range the
  International ISBN Agency has assigned. Validity therefore depends on the range snapshot:
  the embedded `Bookland.Ranges.default/0`, or a `%Bookland.Ranges{}` passed as the last
  argument.

  For live book metadata and catalogue lookups, see https://isbn.io.
  """

  alias Bookland.{CheckDigitError, ISBN, Ranges}

  @language_prefixes %{
    "97887" => "da",
    "9783" => "de",
    "978960" => "el",
    "978618" => "el",
    "9780" => "en",
    "9781" => "en",
    "9798" => "en",
    "97884" => "es",
    "978950" => "es",
    "978956" => "es",
    "978958" => "es",
    "978959" => "es",
    "978968" => "es",
    "978970" => "es",
    "978987" => "es",
    "978607" => "es",
    "978951" => "fi",
    "978952" => "fi",
    "9782" => "fr",
    "97910" => "fr",
    "978963" => "hu",
    "978615" => "hu",
    "97888" => "it",
    "97912" => "it",
    "9784" => "ja",
    "97889" => "ko",
    "97911" => "ko",
    "97890" => "nl",
    "97894" => "nl",
    "97882" => "no",
    "97883" => "pl",
    "97885" => "pt",
    "97865" => "pt",
    "978972" => "pt",
    "978989" => "pt",
    "978973" => "ro",
    "978606" => "ro",
    "97891" => "sv",
    "978975" => "tr",
    "978605" => "tr",
    "978625" => "tr",
    "9787" => "zh",
    "978957" => "zh",
    "978986" => "zh"
  }

  @doc """
  Strips a leading `ISBN` / `ISBN-10` / `ISBN-13` label, drops ASCII and Unicode
  hyphens, dashes, spaces, tabs, and no-break spaces, and normalizes lowercase
  `"x"` to `"X"`. All other characters (including `"\\n"`) are preserved.
  """
  @spec clean(String.t()) :: String.t()
  def clean(input) when is_binary(input) do
    input
    |> strip_leading_label()
    |> clean_chars(<<>>)
  end

  @doc """
  Computes the modulo-11 check character (`"0"`..`"9"` or `"X"`) for exactly
  9 ASCII digits, returning `nil` for any other input.
  """
  @spec check_digit_10(String.t()) :: String.t() | nil
  def check_digit_10(first9) when is_binary(first9) do
    if byte_size(first9) == 9 and ascii_digits?(first9) do
      check_digit_10_unchecked(first9)
    else
      nil
    end
  end

  @doc """
  Computes the modulo-10 (weights 1 and 3) check digit (`"0"`..`"9"`) for
  exactly 12 ASCII digits, returning `nil` for any other input.
  """
  @spec check_digit_13(String.t()) :: String.t() | nil
  def check_digit_13(first12) when is_binary(first12) do
    if byte_size(first12) == 12 and ascii_digits?(first12) do
      check_digit_13_unchecked(first12)
    else
      nil
    end
  end

  @doc """
  Cleans `input` and reports whether it is shaped like an ISBN-10 or a `978`/`979` ISBN-13
  and ends in the right check digit.

  Does not consult the range table, so it also accepts numbers the International ISBN Agency
  has not assigned, such as `979-0` ISMNs. Use `valid?/2` to check for a real ISBN.
  """
  @spec valid_check_digit?(String.t()) :: boolean()
  def valid_check_digit?(input) when is_binary(input) do
    cleaned = clean(input)

    cond do
      isbn13_shaped?(cleaned) ->
        check_digit_13_unchecked(binary_part(cleaned, 0, 12)) == binary_part(cleaned, 12, 1)

      isbn10_shaped?(cleaned) ->
        check_digit_10_unchecked(binary_part(cleaned, 0, 9)) == binary_part(cleaned, 9, 1)

      true ->
        false
    end
  end

  @doc """
  Cleans `input` and reports whether it is a valid ISBN-10: one with the right check digit,
  inside a range `ranges` (`Bookland.Ranges.default/0` unless given) lists as assigned.
  """
  @spec valid_10?(String.t()) :: boolean()
  @spec valid_10?(String.t(), Ranges.t()) :: boolean()
  def valid_10?(input, %Ranges{} = ranges \\ Ranges.default()) when is_binary(input) do
    Ranges.valid_10?(ranges, input)
  end

  @doc """
  Cleans `input` and reports whether it is a valid `978` or `979` ISBN-13: one with the right
  check digit, inside a range `ranges` (`Bookland.Ranges.default/0` unless given) lists as
  assigned.
  """
  @spec valid_13?(String.t()) :: boolean()
  @spec valid_13?(String.t(), Ranges.t()) :: boolean()
  def valid_13?(input, %Ranges{} = ranges \\ Ranges.default()) when is_binary(input) do
    Ranges.valid_13?(ranges, input)
  end

  @doc """
  Cleans `input` and reports whether it is a valid ISBN-10 or ISBN-13: one with the right
  check digit, inside a range `ranges` (`Bookland.Ranges.default/0` unless given) lists as
  assigned.

  Validity therefore depends on the range snapshot. `valid_check_digit?/1` checks shape and
  check digit alone.
  """
  @spec valid?(String.t()) :: boolean()
  @spec valid?(String.t(), Ranges.t()) :: boolean()
  def valid?(input, %Ranges{} = ranges \\ Ranges.default()) when is_binary(input) do
    Ranges.valid?(ranges, input)
  end

  @doc """
  Cleans `input` and returns `{:ok, isbn13}` with its canonical 13-digit ISBN-13.

  Returns `{:error, :not_isbn}` when `input` is not shaped like an ISBN-10 or `978`/`979`
  ISBN-13, `{:error, :unassigned}` when it is outside the ranges `ranges`
  (`Bookland.Ranges.default/0` unless given) lists as assigned, and
  `{:error, %Bookland.CheckDigitError{}}` when it is inside one with the wrong check digit,
  so a correction is always an ISBN.
  """
  @spec parse(String.t()) ::
          {:ok, String.t()} | {:error, :not_isbn | :unassigned | CheckDigitError.t()}
  @spec parse(String.t(), Ranges.t()) ::
          {:ok, String.t()} | {:error, :not_isbn | :unassigned | CheckDigitError.t()}
  def parse(input, %Ranges{} = ranges \\ Ranges.default()) when is_binary(input) do
    Ranges.parse(ranges, input)
  end

  @doc """
  Cleans `input` and returns its canonical 13-digit ISBN-13, raising
  `Bookland.InvalidISBNError`, `Bookland.UnassignedISBNError`, or `Bookland.CheckDigitError`
  where `parse/2` returns an error.
  """
  @spec parse!(String.t()) :: String.t()
  @spec parse!(String.t(), Ranges.t()) :: String.t()
  def parse!(input, %Ranges{} = ranges \\ Ranges.default()) when is_binary(input) do
    Ranges.parse!(ranges, input)
  end

  @doc """
  Cleans and validates `input`, converting a valid ISBN-10 to its `978` ISBN-13
  and returning a valid ISBN-13 as 13 digits. Returns `nil` for invalid shapes,
  unassigned ranges, or bad check digits.
  """
  @spec to_13(String.t()) :: String.t() | nil
  @spec to_13(String.t(), Ranges.t()) :: String.t() | nil
  def to_13(input, %Ranges{} = ranges \\ Ranges.default()) when is_binary(input) do
    Ranges.to_13(ranges, input)
  end

  @doc """
  Cleans and validates `input`, converting a valid `978` ISBN-13 to its
  10-character ISBN-10 and returning a valid ISBN-10 as 10 characters. Returns
  `nil` for `979` ISBNs, invalid shapes, unassigned ranges, or bad check digits.
  """
  @spec to_10(String.t()) :: String.t() | nil
  @spec to_10(String.t(), Ranges.t()) :: String.t() | nil
  def to_10(input, %Ranges{} = ranges \\ Ranges.default()) when is_binary(input) do
    Ranges.to_10(ranges, input)
  end

  @doc """
  Cleans `input` and splits an ISBN-13-shaped or ISBN-10-shaped code into
  hyphen-separated parts using `Bookland.Ranges.default/0`.
  """
  @spec hyphenate(String.t()) :: String.t()
  def hyphenate(input) when is_binary(input) do
    Ranges.hyphenate(Ranges.default(), input)
  end

  @doc """
  Cleans `input` and splits an ISBN-13-shaped or ISBN-10-shaped code into
  hyphen-separated parts using `ranges`.
  """
  @spec hyphenate(String.t(), Ranges.t()) :: String.t()
  def hyphenate(input, %Ranges{} = ranges) when is_binary(input) do
    Ranges.hyphenate(ranges, input)
  end

  @doc """
  Parses and validates `input`, then decodes its structural segments against
  `Bookland.Ranges.default/0`. Returns `nil` for invalid shapes, unassigned ranges,
  or bad check digits.
  """
  @spec decode(String.t()) :: ISBN.t() | nil
  def decode(input) when is_binary(input) do
    Ranges.decode(Ranges.default(), input)
  end

  @doc """
  Parses and validates `input`, then decodes its structural segments against
  `ranges`. Returns `nil` for invalid shapes, unassigned ranges, or bad check digits.
  """
  @spec decode(String.t(), Ranges.t()) :: ISBN.t() | nil
  def decode(input, %Ranges{} = ranges) when is_binary(input) do
    Ranges.decode(ranges, input)
  end

  @doc """
  Cleans `input` and returns the two-letter ISO 639-1 language code for
  single-language ISBN registration groups, or `nil` when the group is
  multilingual, unknown, or `input` is not ISBN-shaped. Does not verify the check digit.
  """
  @spec language(String.t()) :: String.t() | nil
  def language(input) when is_binary(input) do
    cleaned = clean(input)

    prefix12 =
      cond do
        isbn13_shaped?(cleaned) -> binary_part(cleaned, 0, 12)
        isbn10_shaped?(cleaned) -> "978" <> binary_part(cleaned, 0, 9)
        true -> nil
      end

    if is_nil(prefix12) do
      nil
    else
      Map.get(@language_prefixes, binary_part(prefix12, 0, 6)) ||
        Map.get(@language_prefixes, binary_part(prefix12, 0, 5)) ||
        Map.get(@language_prefixes, binary_part(prefix12, 0, 4))
    end
  end

  @doc false
  def isbn10_shaped?(cleaned) when byte_size(cleaned) == 10 do
    ascii_digits?(binary_part(cleaned, 0, 9)) and
      isbn10_check_char?(:binary.at(cleaned, 9))
  end

  def isbn10_shaped?(_), do: false

  @doc false
  def isbn13_shaped?(<<"978", rest::binary-size(10)>>), do: ascii_digits?(rest)
  def isbn13_shaped?(<<"979", rest::binary-size(10)>>), do: ascii_digits?(rest)
  def isbn13_shaped?(_), do: false

  defp isbn10_check_char?(b), do: (b >= ?0 and b <= ?9) or b == ?X

  defp ascii_digits?(<<>>), do: false
  defp ascii_digits?(bin), do: all_ascii_digits?(bin)

  defp all_ascii_digits?(<<>>), do: true

  defp all_ascii_digits?(<<b, rest::binary>>) when b >= ?0 and b <= ?9 do
    all_ascii_digits?(rest)
  end

  defp all_ascii_digits?(_), do: false

  defp check_digit_10_unchecked(<<d1, d2, d3, d4, d5, d6, d7, d8, d9>>) do
    sum =
      (d1 - ?0) * 10 +
        (d2 - ?0) * 9 +
        (d3 - ?0) * 8 +
        (d4 - ?0) * 7 +
        (d5 - ?0) * 6 +
        (d6 - ?0) * 5 +
        (d7 - ?0) * 4 +
        (d8 - ?0) * 3 +
        (d9 - ?0) * 2

    case rem(11 - rem(sum, 11), 11) do
      10 -> "X"
      d -> <<?0 + d>>
    end
  end

  defp check_digit_13_unchecked(<<d1, d2, d3, d4, d5, d6, d7, d8, d9, d10, d11, d12>>) do
    sum =
      d1 - ?0 +
        (d2 - ?0) * 3 +
        (d3 - ?0) +
        (d4 - ?0) * 3 +
        (d5 - ?0) +
        (d6 - ?0) * 3 +
        (d7 - ?0) +
        (d8 - ?0) * 3 +
        (d9 - ?0) +
        (d10 - ?0) * 3 +
        (d11 - ?0) +
        (d12 - ?0) * 3

    <<?0 + rem(10 - rem(sum, 10), 10)>>
  end

  defp strip_leading_label(input) do
    case skip_ascii_ws(input) do
      <<i, s, b, n, rest::binary>>
      when i in [?i, ?I] and s in [?s, ?S] and b in [?b, ?B] and n in [?n, ?N] ->
        rest
        |> strip_optional_width()
        |> skip_ascii_ws()
        |> strip_optional_colon()

      _ ->
        input
    end
  end

  defp skip_ascii_ws(<<c, rest::binary>>) when c in [?\s, ?\t, ?\n, ?\f, ?\r] do
    skip_ascii_ws(rest)
  end

  defp skip_ascii_ws(bin), do: bin

  defp strip_optional_width(<<"-1", d, rest::binary>>) when d in [?0, ?3], do: rest
  defp strip_optional_width(<<"1", d, rest::binary>>) when d in [?0, ?3], do: rest
  defp strip_optional_width(bin), do: bin

  defp strip_optional_colon(<<?:, rest::binary>>), do: rest
  defp strip_optional_colon(bin), do: bin

  defp clean_chars(<<>>, acc), do: acc

  defp clean_chars(<<c, rest::binary>>, acc) when c in [?-, ?\s, ?\t] do
    clean_chars(rest, acc)
  end

  defp clean_chars(<<?x, rest::binary>>, acc) do
    clean_chars(rest, <<acc::binary, ?X>>)
  end

  defp clean_chars(<<cp::utf8, rest::binary>>, acc)
       when cp == 0x00A0 or (cp >= 0x2010 and cp <= 0x2015) or cp == 0x2212 do
    clean_chars(rest, acc)
  end

  defp clean_chars(<<cp::utf8, rest::binary>>, acc) do
    clean_chars(rest, <<acc::binary, cp::utf8>>)
  end

  defp clean_chars(<<byte, rest::binary>>, acc) do
    clean_chars(rest, <<acc::binary, byte>>)
  end
end
