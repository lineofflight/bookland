defmodule Bookland.ConformanceTest do
  use ExUnit.Case, async: true

  alias Bookland.{CheckDigitError, ISBN, InvalidISBNError, UnassignedISBNError}

  @spec_path Path.expand("../../spec/tests.json", __DIR__)
  @external_resource @spec_path
  @suite JSON.decode!(File.read!(@spec_path))

  @expected_keys MapSet.new([
                   "clean",
                   "check_digit_10",
                   "check_digit_13",
                   "valid_10",
                   "valid_13",
                   "valid",
                   "valid_check_digit",
                   "parse",
                   "to_13",
                   "to_10",
                   "hyphenate",
                   "decode",
                   "language",
                   "groups"
                 ])

  test "covers every operation in spec/tests.json" do
    assert MapSet.new(Map.keys(@suite)) == @expected_keys
  end

  test "clean/1 passes conformance suite" do
    for %{"input" => input, "expected" => expected} <- @suite["clean"] do
      assert Bookland.clean(input) == expected,
             "clean(#{inspect(input)}) != #{inspect(expected)}"
    end
  end

  test "check_digit_10/1 passes conformance suite" do
    for %{"input" => input, "expected" => expected} <- @suite["check_digit_10"] do
      assert Bookland.check_digit_10(input) == expected,
             "check_digit_10(#{inspect(input)}) != #{inspect(expected)}"
    end
  end

  test "check_digit_13/1 passes conformance suite" do
    for %{"input" => input, "expected" => expected} <- @suite["check_digit_13"] do
      assert Bookland.check_digit_13(input) == expected,
             "check_digit_13(#{inspect(input)}) != #{inspect(expected)}"
    end
  end

  test "valid_10?/1 passes conformance suite" do
    for %{"input" => input, "expected" => expected} <- @suite["valid_10"] do
      assert Bookland.valid_10?(input) == expected,
             "valid_10?(#{inspect(input)}) != #{inspect(expected)}"
    end
  end

  test "valid_13?/1 passes conformance suite" do
    for %{"input" => input, "expected" => expected} <- @suite["valid_13"] do
      assert Bookland.valid_13?(input) == expected,
             "valid_13?(#{inspect(input)}) != #{inspect(expected)}"
    end
  end

  test "valid?/1 passes conformance suite" do
    for %{"input" => input, "expected" => expected} <- @suite["valid"] do
      assert Bookland.valid?(input) == expected,
             "valid?(#{inspect(input)}) != #{inspect(expected)}"
    end
  end

  test "valid_check_digit?/1 passes conformance suite" do
    for %{"input" => input, "expected" => expected} <- @suite["valid_check_digit"] do
      assert Bookland.valid_check_digit?(input) == expected,
             "valid_check_digit?(#{inspect(input)}) != #{inspect(expected)}"
    end
  end

  test "parse/1 and parse!/1 pass conformance suite" do
    for tc <- @suite["parse"] do
      input = tc["input"]

      case tc["status"] do
        "valid" ->
          expected = tc["isbn13"]
          assert Bookland.parse(input) == {:ok, expected}
          assert Bookland.parse!(input) == expected

        "not_isbn" ->
          assert Bookland.parse(input) == {:error, :not_isbn}

          err = assert_raise InvalidISBNError, fn -> Bookland.parse!(input) end
          assert err.input == input
          assert Exception.message(err) =~ "not an ISBN"

        "unassigned" ->
          assert Bookland.parse(input) == {:error, :unassigned}

          err = assert_raise UnassignedISBNError, fn -> Bookland.parse!(input) end
          assert err.input == input
          assert Exception.message(err) =~ "unassigned ISBN"

        "check_digit" ->
          expected_err = %CheckDigitError{
            given: tc["given"],
            corrected: tc["corrected"],
            isbn13: tc["isbn13"]
          }

          assert Bookland.parse(input) == {:error, expected_err}

          err = assert_raise CheckDigitError, fn -> Bookland.parse!(input) end
          assert err == expected_err
          assert Exception.message(err) =~ "bad check digit: #{tc["given"]} should end in "
      end
    end
  end

  test "to_13/1 passes conformance suite" do
    for %{"input" => input, "expected" => expected} <- @suite["to_13"] do
      assert Bookland.to_13(input) == expected,
             "to_13(#{inspect(input)}) != #{inspect(expected)}"
    end
  end

  test "to_10/1 passes conformance suite" do
    for %{"input" => input, "expected" => expected} <- @suite["to_10"] do
      assert Bookland.to_10(input) == expected,
             "to_10(#{inspect(input)}) != #{inspect(expected)}"
    end
  end

  test "hyphenate/1 passes conformance suite" do
    for %{"input" => input, "expected" => expected} <- @suite["hyphenate"] do
      assert Bookland.hyphenate(input) == expected,
             "hyphenate(#{inspect(input)}) != #{inspect(expected)}"
    end
  end

  test "decode/1 passes conformance suite" do
    for %{"input" => input, "expected" => expected} <- @suite["decode"] do
      got = Bookland.decode(input)

      if is_nil(expected) do
        assert is_nil(got), "expected nil for decode(#{inspect(input)}), got #{inspect(got)}"
      else
        want = %ISBN{
          isbn13: expected["isbn13"],
          isbn10: expected["isbn10"],
          hyphenated: expected["hyphenated"],
          prefix: expected["prefix"],
          group: expected["group"],
          group_name: expected["group_name"],
          registrant: expected["registrant"],
          publication: expected["publication"],
          check_digit: expected["check_digit"],
          assigned: expected["assigned"],
          language: expected["language"]
        }

        assert got == want
        assert to_string(got) == expected["isbn13"]
      end
    end
  end

  test "language/1 passes conformance suite" do
    for %{"input" => input, "expected" => expected} <- @suite["language"] do
      assert Bookland.language(input) == expected,
             "language(#{inspect(input)}) != #{inspect(expected)}"
    end
  end

  test "Ranges.groups/1 passes conformance suite" do
    names =
      Map.new(
        Bookland.Ranges.groups(Bookland.Ranges.default()),
        &{"#{&1.prefix}-#{&1.group}", &1.name}
      )

    for %{"input" => input, "expected" => expected} <- @suite["groups"] do
      assert names[input] == expected, "groups #{inspect(input)} != #{inspect(expected)}"
    end
  end
end
