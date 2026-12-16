defmodule Bookland do
  @moduledoc """
  Zero-dependency, immutable, offline ISBN-10 and ISBN-13 library.

  Bookland handles pure ISBN operations: cleaning, check digits, validation,
  parsing, ISBN-10/ISBN-13 conversion, range-based hyphenation, structural
  decoding, and registration-group language inference.

  For live book metadata and catalogue lookups, see https://isbn.io.
  """

  alias Bookland.{CheckDigitError, ISBN, InvalidISBNError, Ranges}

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
  Cleans `input` and reports whether it is a valid 10-character ISBN-10.
  """
  @spec valid_10?(String.t()) :: boolean()
  def valid_10?(input) when is_binary(input) do
    cleaned = clean(input)

    isbn10_shaped?(cleaned) and
      check_digit_10_unchecked(binary_part(cleaned, 0, 9)) == binary_part(cleaned, 9, 1)
  end

  @doc """
  Cleans `input` and reports whether it is a valid `978` or `979` ISBN-13.
  """
  @spec valid_13?(String.t()) :: boolean()
  def valid_13?(input) when is_binary(input) do
    cleaned = clean(input)

    isbn13_shaped?(cleaned) and
      check_digit_13_unchecked(binary_part(cleaned, 0, 12)) == binary_part(cleaned, 12, 1)
  end

  @doc """
  Cleans `input` and reports whether it is a valid ISBN-10 or ISBN-13.
  """
  @spec valid?(String.t()) :: boolean()
  def valid?(input) when is_binary(input) do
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
  Cleans `input` and returns `{:ok, isbn13}` with its canonical 13-digit ISBN-13.

  Returns `{:error, %Bookland.CheckDigitError{}}` when `input` is shaped like an
  ISBN-10 or `978`/`979` ISBN-13 with the wrong check digit, and
  `{:error, :not_isbn}` otherwise.
  """
  @spec parse(String.t()) :: {:ok, String.t()} | {:error, :not_isbn | CheckDigitError.t()}
  def parse(input) when is_binary(input) do
    cleaned = clean(input)

    cond do
      isbn13_shaped?(cleaned) ->
        first12 = binary_part(cleaned, 0, 12)
        expected = check_digit_13_unchecked(first12)

        if binary_part(cleaned, 12, 1) == expected do
          {:ok, cleaned}
        else
          corrected = first12 <> expected
          {:error, %CheckDigitError{given: cleaned, corrected: corrected, isbn13: corrected}}
        end

      isbn10_shaped?(cleaned) ->
        first9 = binary_part(cleaned, 0, 9)
        expected10 = check_digit_10_unchecked(first9)
        prefix12 = "978" <> first9
        isbn13 = prefix12 <> check_digit_13_unchecked(prefix12)

        if binary_part(cleaned, 9, 1) == expected10 do
          {:ok, isbn13}
        else
          corrected10 = first9 <> expected10
          {:error, %CheckDigitError{given: cleaned, corrected: corrected10, isbn13: isbn13}}
        end

      true ->
        {:error, :not_isbn}
    end
  end

  @doc """
  Cleans `input` and returns its canonical 13-digit ISBN-13, raising
  `Bookland.CheckDigitError` or `Bookland.InvalidISBNError` on invalid input.
  """
  @spec parse!(String.t()) :: String.t()
  def parse!(input) when is_binary(input) do
    case parse(input) do
      {:ok, isbn13} -> isbn13
      {:error, %CheckDigitError{} = err} -> raise err
      {:error, :not_isbn} -> raise InvalidISBNError, input: input
    end
  end

  @doc """
  Cleans and validates `input`, converting a valid ISBN-10 to its `978` ISBN-13
  and returning a valid ISBN-13 as 13 digits. Returns `nil` for invalid shapes
  or bad check digits.
  """
  @spec to_13(String.t()) :: String.t() | nil
  def to_13(input) when is_binary(input) do
    case parse(input) do
      {:ok, isbn13} -> isbn13
      {:error, _} -> nil
    end
  end

  @doc """
  Cleans and validates `input`, converting a valid `978` ISBN-13 to its
  10-character ISBN-10 and returning a valid ISBN-10 as 10 characters. Returns
  `nil` for `979` ISBNs, invalid shapes, or bad check digits.
  """
  @spec to_10(String.t()) :: String.t() | nil
  def to_10(input) when is_binary(input) do
    cleaned = clean(input)

    cond do
      isbn10_shaped?(cleaned) and
          check_digit_10_unchecked(binary_part(cleaned, 0, 9)) == binary_part(cleaned, 9, 1) ->
        cleaned

      isbn13_shaped?(cleaned) and binary_part(cleaned, 0, 3) == "978" and
          check_digit_13_unchecked(binary_part(cleaned, 0, 12)) == binary_part(cleaned, 12, 1) ->
        first9 = binary_part(cleaned, 3, 9)
        first9 <> check_digit_10_unchecked(first9)

      true ->
        nil
    end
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
  `Bookland.Ranges.default/0`. Returns `nil` for invalid inputs or bad check digits.
  """
  @spec decode(String.t()) :: ISBN.t() | nil
  def decode(input) when is_binary(input) do
    Ranges.decode(Ranges.default(), input)
  end

  @doc """
  Parses and validates `input`, then decodes its structural segments against
  `ranges`. Returns `nil` for invalid inputs or bad check digits.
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
