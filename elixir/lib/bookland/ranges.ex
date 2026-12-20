defmodule Bookland.Ranges.Parser do
  @moduledoc false

  alias Bookland.RangesError

  @spec parse(String.t()) :: {:ok, map()} | {:error, RangesError.t()}
  def parse(json) when is_binary(json) do
    {:ok, parse!(json)}
  rescue
    e in [RangesError] -> {:error, e}
    e in [JSON.DecodeError] -> {:error, %RangesError{message: Exception.message(e)}}
  end

  @spec parse!(String.t()) :: map()
  def parse!(json) when is_binary(json) do
    raw =
      try do
        JSON.decode!(json)
      rescue
        e in [JSON.DecodeError] ->
          reraise RangesError, [message: Exception.message(e)], __STACKTRACE__
      end

    unless is_map(raw) do
      raise RangesError, message: "ranges payload must be a JSON object"
    end

    source = parse_optional_string!(raw, "source")
    serial = parse_optional_string!(raw, "serial")
    date = parse_optional_string!(raw, "date")
    prefixes = parse_prefixes!(Map.get(raw, "prefixes"))
    groups = parse_groups!(Map.get(raw, "groups"))

    %{
      source: source,
      serial: serial,
      date: date,
      prefixes: prefixes,
      groups: groups
    }
  end

  defp parse_optional_string!(map, key) do
    case Map.get(map, key) do
      nil -> ""
      val when is_binary(val) -> val
      _ -> raise RangesError, message: "#{key} must be a string"
    end
  end

  defp parse_prefixes!(prefixes) when is_map(prefixes) and map_size(prefixes) > 0 do
    Map.new(prefixes, fn
      {prefix, raw_rules} when is_binary(prefix) ->
        {prefix, parse_rules!(raw_rules, "prefix #{prefix}")}

      _ ->
        raise RangesError, message: "prefix keys must be strings"
    end)
  end

  defp parse_prefixes!(_) do
    raise RangesError, message: "ranges payload must contain non-empty prefixes"
  end

  defp parse_groups!(groups) when is_map(groups) and map_size(groups) > 0 do
    Map.new(groups, fn
      {key, %{"name" => name, "ranges" => raw_rules}}
      when is_binary(key) and is_binary(name) ->
        {key, %{name: name, ranges: parse_rules!(raw_rules, "group #{key}")}}

      {key, _} ->
        raise RangesError, message: "invalid group entry for #{inspect(key)}"
    end)
  end

  defp parse_groups!(_) do
    raise RangesError, message: "ranges payload must contain non-empty groups"
  end

  defp parse_rules!(rules, context) when is_list(rules) do
    Enum.map(rules, fn
      [low, high, length]
      when is_integer(low) and is_integer(high) and is_integer(length) and
             low >= 0 and high >= low and high <= 9_999_999 and
             length >= 1 and length <= 7 ->
        {low, high, length}

      other ->
        raise RangesError, message: "invalid range rule #{inspect(other)} in #{context}"
    end)
  end

  defp parse_rules!(_, context) do
    raise RangesError, message: "ranges for #{context} must be a list"
  end
end

defmodule Bookland.Ranges do
  @moduledoc """
  Immutable snapshot of the International ISBN Agency range table.

  `default/0` returns the embedded range snapshot compiled from `priv/ranges.json`.
  `from_json/1` and `from_file/1` parse custom snapshots into independent
  `%Bookland.Ranges{}` structs without mutating `default/0`.

  The table decides which numbers are ISBNs: `valid?/2`, `parse/2`, `to_13/2`, `to_10/2`,
  and `decode/2` accept a number only when it falls in a range the struct lists as assigned.
  """

  alias Bookland.{CheckDigitError, Group, ISBN, InvalidISBNError, RangesError}
  alias Bookland.UnassignedISBNError
  alias Bookland.Ranges.Parser

  @ranges_path Path.expand("../../priv/ranges.json", __DIR__)
  @external_resource @ranges_path
  @parsed_default Parser.parse!(File.read!(@ranges_path))

  @derive {Inspect, only: [:source, :serial, :date]}
  @enforce_keys [:source, :serial, :date, :prefixes, :groups]
  defstruct [:source, :serial, :date, :prefixes, :groups]

  @type rule :: {non_neg_integer(), non_neg_integer(), 1..7}
  @type group :: %{name: String.t(), ranges: [rule()]}

  @type t :: %__MODULE__{
          source: String.t(),
          serial: String.t(),
          date: String.t(),
          prefixes: %{optional(String.t()) => [rule()]},
          groups: %{optional(String.t()) => group()}
        }

  @default_source @parsed_default.source
  @default_serial @parsed_default.serial
  @default_date @parsed_default.date
  @default_prefixes @parsed_default.prefixes
  @default_groups @parsed_default.groups

  @doc """
  Returns the immutable International ISBN Agency range table embedded at compile time.
  """
  @spec default() :: t()
  def default do
    %__MODULE__{
      source: @default_source,
      serial: @default_serial,
      date: @default_date,
      prefixes: @default_prefixes,
      groups: @default_groups
    }
  end

  @doc """
  Parses a `ranges.json` payload into a new `%Bookland.Ranges{}` struct without modifying `default/0`.
  """
  @spec from_json(String.t()) :: {:ok, t()} | {:error, RangesError.t()}
  def from_json(json) when is_binary(json) do
    case Parser.parse(json) do
      {:ok, parsed} -> {:ok, struct!(__MODULE__, parsed)}
      {:error, _} = err -> err
    end
  end

  @doc """
  Parses a `ranges.json` payload into a new `%Bookland.Ranges{}` struct or raises `Bookland.RangesError`.
  """
  @spec from_json!(String.t()) :: t()
  def from_json!(json) when is_binary(json) do
    struct!(__MODULE__, Parser.parse!(json))
  end

  @doc """
  Reads a `ranges.json` file from `path` and parses it into a new `%Bookland.Ranges{}` struct
  without modifying `default/0`.
  """
  @spec from_file(Path.t()) :: {:ok, t()} | {:error, File.posix() | RangesError.t()}
  def from_file(path) when is_binary(path) do
    with {:ok, content} <- File.read(path) do
      from_json(content)
    end
  end

  @doc """
  Reads a `ranges.json` file from `path` and parses it into a new `%Bookland.Ranges{}` struct,
  raising `File.Error` or `Bookland.RangesError` on failure.
  """
  @spec from_file!(Path.t()) :: t()
  def from_file!(path) when is_binary(path) do
    path |> File.read!() |> from_json!()
  end

  @doc """
  Lists the registration groups in `ranges` as `%Bookland.Group{}` structs, sorted by prefix
  and then by group as strings, so `979-10` comes before `979-8`.
  """
  @spec groups(t()) :: [Group.t()]
  def groups(%__MODULE__{groups: groups}) do
    for {key, %{name: name}} <- Enum.sort(groups) do
      [prefix | rest] = String.split(key, "-", parts: 2)
      %Group{prefix: prefix, group: List.first(rest, ""), name: name}
    end
  end

  @doc """
  Cleans `input` and splits an ISBN-13-shaped or ISBN-10-shaped code into hyphen-separated
  segments using `ranges`.

  Returns the cleaned input unhyphenated when the group or registrant range is unassigned
  or the input is not ISBN-shaped. Does not verify the check digit.
  """
  @spec hyphenate(t(), String.t()) :: String.t()
  def hyphenate(%__MODULE__{} = ranges, input) when is_binary(input) do
    cleaned = Bookland.clean(input)

    case prefix12_for_shape(cleaned) do
      nil ->
        cleaned

      prefix12 ->
        case parts(ranges, prefix12) do
          {prefix, group, _group_name, registrant, publication} when is_binary(publication) ->
            check = binary_part(cleaned, byte_size(cleaned) - 1, 1)

            if byte_size(cleaned) == 10 do
              group <> "-" <> registrant <> "-" <> publication <> "-" <> check
            else
              prefix <> "-" <> group <> "-" <> registrant <> "-" <> publication <> "-" <> check
            end

          _ ->
            cleaned
        end
    end
  end

  @doc """
  Cleans `input` and reports whether it is a valid ISBN-10: one with the right check digit,
  inside a range `ranges` lists as assigned.
  """
  @spec valid_10?(t(), String.t()) :: boolean()
  def valid_10?(%__MODULE__{} = ranges, input) when is_binary(input) do
    cleaned = Bookland.clean(input)
    Bookland.isbn10_shaped?(cleaned) and match?({:ok, _}, parse_cleaned(ranges, cleaned))
  end

  @doc """
  Cleans `input` and reports whether it is a valid `978` or `979` ISBN-13: one with the right
  check digit, inside a range `ranges` lists as assigned.
  """
  @spec valid_13?(t(), String.t()) :: boolean()
  def valid_13?(%__MODULE__{} = ranges, input) when is_binary(input) do
    cleaned = Bookland.clean(input)
    Bookland.isbn13_shaped?(cleaned) and match?({:ok, _}, parse_cleaned(ranges, cleaned))
  end

  @doc """
  Cleans `input` and reports whether it is a valid ISBN-10 or ISBN-13: one with the right
  check digit, inside a range `ranges` lists as assigned.
  """
  @spec valid?(t(), String.t()) :: boolean()
  def valid?(%__MODULE__{} = ranges, input) when is_binary(input) do
    match?({:ok, _}, parse(ranges, input))
  end

  @doc """
  Cleans `input` and returns `{:ok, isbn13}` with its canonical 13-digit ISBN-13.

  Returns `{:error, :not_isbn}` when `input` is not shaped like an ISBN,
  `{:error, :unassigned}` when it is outside the ranges `ranges` lists as assigned, and
  `{:error, %Bookland.CheckDigitError{}}` when it is inside one with the wrong check digit,
  so a correction is always an ISBN.
  """
  @spec parse(t(), String.t()) ::
          {:ok, String.t()} | {:error, :not_isbn | :unassigned | CheckDigitError.t()}
  def parse(%__MODULE__{} = ranges, input) when is_binary(input) do
    parse_cleaned(ranges, Bookland.clean(input))
  end

  @doc """
  Cleans `input` and returns its canonical 13-digit ISBN-13, raising
  `Bookland.InvalidISBNError`, `Bookland.UnassignedISBNError`, or `Bookland.CheckDigitError`
  where `parse/2` returns an error.
  """
  @spec parse!(t(), String.t()) :: String.t()
  def parse!(%__MODULE__{} = ranges, input) when is_binary(input) do
    case parse(ranges, input) do
      {:ok, isbn13} -> isbn13
      {:error, %CheckDigitError{} = err} -> raise err
      {:error, :unassigned} -> raise UnassignedISBNError, input: input
      {:error, :not_isbn} -> raise InvalidISBNError, input: input
    end
  end

  @doc """
  Cleans and validates `input` using `ranges`, converting a valid ISBN-10 to its `978`
  ISBN-13 and returning a valid ISBN-13 as 13 digits. Returns `nil` for invalid shapes,
  unassigned ranges, or bad check digits.
  """
  @spec to_13(t(), String.t()) :: String.t() | nil
  def to_13(%__MODULE__{} = ranges, input) when is_binary(input) do
    case parse(ranges, input) do
      {:ok, isbn13} -> isbn13
      {:error, _} -> nil
    end
  end

  @doc """
  Cleans and validates `input` using `ranges`, converting a valid `978` ISBN-13 to its
  10-character ISBN-10 and returning a valid ISBN-10 as 10 characters. Returns `nil` for
  `979` ISBNs, invalid shapes, unassigned ranges, or bad check digits.
  """
  @spec to_10(t(), String.t()) :: String.t() | nil
  def to_10(%__MODULE__{} = ranges, input) when is_binary(input) do
    case parse(ranges, input) do
      {:ok, isbn13} -> isbn10(isbn13)
      {:error, _} -> nil
    end
  end

  @doc """
  Parses and validates `input`, then decodes its structural segments against `ranges`.

  Returns `%Bookland.ISBN{}` for valid ISBN-10 and ISBN-13 inputs, or `nil` for invalid
  shapes, unassigned ranges, and bad check digits.
  """
  @spec decode(t(), String.t()) :: ISBN.t() | nil
  def decode(%__MODULE__{} = ranges, input) when is_binary(input) do
    case parse(ranges, input) do
      {:ok, isbn13} -> decode_isbn13(ranges, isbn13)
      {:error, _} -> nil
    end
  end

  # `isbn13` has passed `parse/2`, so its group, registrant, and publication are all present.
  defp decode_isbn13(%__MODULE__{} = ranges, isbn13) do
    check_digit = binary_part(isbn13, 12, 1)

    {prefix, group, group_name, registrant, publication} =
      parts(ranges, binary_part(isbn13, 0, 12))

    %ISBN{
      isbn13: isbn13,
      isbn10: isbn10(isbn13),
      hyphenated:
        prefix <> "-" <> group <> "-" <> registrant <> "-" <> publication <> "-" <> check_digit,
      prefix: prefix,
      group: group,
      group_name: group_name,
      registrant: registrant,
      publication: publication,
      check_digit: check_digit,
      assigned: true,
      language: Bookland.language(isbn13)
    }
  end

  defp parse_cleaned(ranges, cleaned) do
    case prefix12_for_shape(cleaned) do
      nil ->
        {:error, :not_isbn}

      prefix12 ->
        isbn13 = prefix12 <> Bookland.check_digit_13(prefix12)
        corrected = if byte_size(cleaned) == 10, do: isbn10(isbn13), else: isbn13

        cond do
          not assigned?(ranges, prefix12) ->
            {:error, :unassigned}

          cleaned == corrected ->
            {:ok, isbn13}

          true ->
            {:error, %CheckDigitError{given: cleaned, corrected: corrected, isbn13: isbn13}}
        end
    end
  end

  defp isbn10(<<"978", first9::binary-size(9), _check>>) do
    first9 <> Bookland.check_digit_10(first9)
  end

  defp isbn10(_isbn13), do: nil

  # Reports whether `prefix12`, the first 12 digits of an ISBN-13, falls in a registrant
  # range `ranges` lists, leaving at least one publication digit.
  defp assigned?(ranges, prefix12) do
    match?({_, _, _, _, publication} when is_binary(publication), parts(ranges, prefix12))
  end

  defp prefix12_for_shape(cleaned) do
    cond do
      Bookland.isbn13_shaped?(cleaned) -> binary_part(cleaned, 0, 12)
      Bookland.isbn10_shaped?(cleaned) -> "978" <> binary_part(cleaned, 0, 9)
      true -> nil
    end
  end

  defp parts(%__MODULE__{prefixes: prefixes, groups: groups}, prefix12) do
    prefix = binary_part(prefix12, 0, 3)
    after_prefix = binary_part(prefix12, 3, 9)
    prefix_rules = Map.get(prefixes, prefix, [])

    case match_part(prefix_rules, after_prefix) do
      grp when is_binary(grp) and byte_size(grp) < 9 ->
        case Map.fetch(groups, prefix <> "-" <> grp) do
          {:ok, %{name: group_name, ranges: group_rules}} ->
            grp_len = byte_size(grp)
            rest_len = 9 - grp_len
            rest = binary_part(after_prefix, grp_len, rest_len)

            case match_part(group_rules, rest) do
              reg when is_binary(reg) and byte_size(reg) < rest_len ->
                reg_len = byte_size(reg)
                pub = binary_part(rest, reg_len, rest_len - reg_len)
                {prefix, grp, group_name, reg, pub}

              _ ->
                {prefix, grp, group_name, nil, nil}
            end

          :error ->
            {prefix, nil, nil, nil, nil}
        end

      _ ->
        {prefix, nil, nil, nil, nil}
    end
  end

  defp match_part([], _digits), do: nil

  defp match_part(rules, digits) do
    val = scale_seven_digits(digits, 0, 0)
    digits_len = byte_size(digits)

    Enum.find_value(rules, fn {low, high, length} ->
      if val >= low and val <= high do
        if length <= digits_len, do: binary_part(digits, 0, length), else: nil
      end
    end)
  end

  defp scale_seven_digits(_digits, 7, acc), do: acc

  defp scale_seven_digits(digits, idx, acc) when idx < byte_size(digits) do
    byte = :binary.at(digits, idx)
    scale_seven_digits(digits, idx + 1, acc * 10 + (byte - ?0))
  end

  defp scale_seven_digits(digits, idx, acc) do
    scale_seven_digits(digits, idx + 1, acc * 10)
  end
end
