defmodule Bookland.RangesTest do
  use ExUnit.Case, async: true

  alias Bookland.{CheckDigitError, Group, ISBN, InvalidISBNError, Ranges, RangesError}

  @custom_ranges_json """
  {
    "source": "https://example.test/custom-ranges.xml",
    "serial": "custom-serial-001",
    "date": "Wed, 16 Dec 2026 00:00:00 UTC",
    "prefixes": {
      "978": [[0, 5999999, 1], [9990000, 9999999, 5]]
    },
    "groups": {
      "978-0": {
        "name": "Custom English",
        "ranges": [[0, 9999999, 4]]
      },
      "978-99992": {
        "name": "Full Length Registrant",
        "ranges": [[5000000, 5999999, 4]]
      }
    }
  }
  """

  test "priv/ranges.json matches root ../../ranges.json byte for byte" do
    embedded = File.read!(Path.expand("../priv/ranges.json", __DIR__))
    canonical = File.read!(Path.expand("../../ranges.json", __DIR__))
    assert embedded == canonical
  end

  test "LICENSE matches root ../../LICENSE byte for byte" do
    pkg_license = File.read!(Path.expand("../LICENSE", __DIR__))
    root_license = File.read!(Path.expand("../../LICENSE", __DIR__))
    assert pkg_license == root_license
  end

  test "default/0 exposes snapshot metadata and concise inspect output" do
    d1 = Ranges.default()
    d2 = Ranges.default()

    assert d1 == d2
    assert d1.source == "https://www.isbn-international.org/export_rangemessage.xml"
    assert d1.serial != ""
    assert d1.date != ""
    assert inspect(d1) =~ "Bookland.Ranges"
    refute inspect(d1) =~ "prefixes:"
  end

  test "groups/1 lists registration groups in order" do
    assert Ranges.groups(Ranges.from_json!(@custom_ranges_json)) == [
             %Group{prefix: "978", group: "0", name: "Custom English"},
             %Group{prefix: "978", group: "99992", name: "Full Length Registrant"}
           ]

    keys = Enum.map(Ranges.groups(Ranges.default()), &"#{&1.prefix}-#{&1.group}")
    assert keys == Enum.sort(keys)
  end

  test "from_json/1 and custom ranges do not mutate default/0" do
    assert {:ok, custom} = Ranges.from_json(@custom_ranges_json)
    assert custom == Ranges.from_json!(@custom_ranges_json)

    assert custom.source == "https://example.test/custom-ranges.xml"
    assert custom.serial == "custom-serial-001"
    assert custom.date == "Wed, 16 Dec 2026 00:00:00 UTC"

    assert Bookland.hyphenate("9780141439518", custom) == "978-0-1414-3951-8"
    assert Ranges.hyphenate(custom, "0141439513") == "0-1414-3951-3"
    assert Bookland.hyphenate("9780141439518") == "978-0-14-143951-8"

    assert %ISBN{
             group: "0",
             group_name: "Custom English",
             registrant: "1414",
             publication: "3951",
             hyphenated: "978-0-1414-3951-8",
             assigned: true
           } = Bookland.decode("9780141439518", custom)

    assert Ranges.decode(custom, "9780141439518") == Bookland.decode("9780141439518", custom)

    assert %ISBN{
             group_name: "English language",
             registrant: "14",
             publication: "143951",
             assigned: true
           } = Bookland.decode("9780141439518")

    # Prefix rule matches digit "3", but "978-3" is absent from custom groups.
    assert %ISBN{
             isbn13: "9783161484100",
             hyphenated: "9783161484100",
             group: nil,
             group_name: nil,
             registrant: nil,
             publication: nil,
             assigned: false,
             language: "de"
           } = Ranges.decode(custom, "9783161484100")

    # Registrant rule of length 4 on 5-digit group 99992 leaves 0 publication digits -> unassigned.
    assert %ISBN{
             isbn13: "9789999250009",
             hyphenated: "9789999250009",
             group: "99992",
             group_name: "Full Length Registrant",
             registrant: nil,
             publication: nil,
             assigned: false
           } = Ranges.decode(custom, "9789999250009")

    assert Ranges.hyphenate(custom, "9789999250009") == "9789999250009"
    assert Ranges.decode(custom, "9780141439510") == nil
    assert Ranges.hyphenate(custom, "not an isbn") == "notanisbn"
  end

  test "from_file/1 and from_file!/1 read valid snapshots and report errors" do
    priv_path = Path.expand("../priv/ranges.json", __DIR__)
    assert {:ok, loaded} = Ranges.from_file(priv_path)
    assert loaded.serial == Ranges.default().serial
    assert loaded.date == Ranges.default().date

    tmp_dir = System.tmp_dir!()
    unique = System.unique_integer([:positive])
    custom_path = Path.join(tmp_dir, "bookland_custom_#{unique}.json")
    bad_path = Path.join(tmp_dir, "bookland_bad_#{unique}.json")
    missing_path = Path.join(tmp_dir, "bookland_missing_#{unique}.json")

    try do
      File.write!(custom_path, @custom_ranges_json)
      custom = Ranges.from_file!(custom_path)
      assert Ranges.hyphenate(custom, "0141439513") == "0-1414-3951-3"

      File.write!(bad_path, "{}")
      assert {:error, %RangesError{}} = Ranges.from_file(bad_path)
      assert_raise RangesError, fn -> Ranges.from_file!(bad_path) end

      assert {:error, :enoent} = Ranges.from_file(missing_path)
      assert_raise File.Error, fn -> Ranges.from_file!(missing_path) end
    after
      File.rm(custom_path)
      File.rm(bad_path)
    end
  end

  test "from_json/1 rejects invalid payloads" do
    bad_payloads = [
      "",
      "{",
      "[]",
      "42",
      "{}",
      ~s({"source": 123, "prefixes": {"978": [[0,5999999,1]]}, "groups": {"978-0": {"name": "English", "ranges": []}}}),
      ~s({"prefixes": {}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}),
      ~s({"prefixes": {"978": [[0,5999999,1]]}, "groups": {}}),
      ~s({"prefixes": {"978": "bad"}, "groups": {"978-0": {"name": "English", "ranges": []}}}),
      ~s({"prefixes": {"978": [[0,5999999]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}),
      ~s({"prefixes": {"978": [[0,5999999,1,2]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}),
      ~s({"prefixes": {"978": [[-1,5999999,1]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}),
      ~s({"prefixes": {"978": [[6000000,5999999,1]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}),
      ~s({"prefixes": {"978": [[0,10000000,1]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}),
      ~s({"prefixes": {"978": [[0,5999999,0]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}),
      ~s({"prefixes": {"978": [[0,5999999,8]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}),
      ~s({"prefixes": {"978": [[0,5999999,1.5]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}),
      ~s({"prefixes": {"978": [[0,5999999,1]]}, "groups": {"978-0": {"name": 42, "ranges": []}}})
    ]

    for payload <- bad_payloads do
      assert {:error, %RangesError{}} = Ranges.from_json(payload),
             "expected error for payload: #{payload}"

      assert_raise RangesError, fn -> Ranges.from_json!(payload) end
    end
  end

  test "concurrent operations across processes are deterministic and race-free" do
    custom = Ranges.from_json!(@custom_ranges_json)

    results =
      1..16
      |> Task.async_stream(
        fn _ ->
          for _ <- 1..50 do
            assert Ranges.default().serial != ""
            assert Bookland.hyphenate("9780141439518") == "978-0-14-143951-8"
            assert Bookland.hyphenate("9780141439518", custom) == "978-0-1414-3951-8"
            assert Bookland.decode("0-8044-2957-x").isbn10 == "080442957X"
            assert Bookland.decode("9780141439518", custom).registrant == "1414"
            assert Bookland.parse("ISBN 978-0-14-143951-8") == {:ok, "9780141439518"}
            assert Bookland.language("979-10-375-0000-7") == "fr"
          end

          :ok
        end,
        max_concurrency: 16
      )
      |> Enum.to_list()

    assert Enum.all?(results, &(&1 == {:ok, :ok}))
  end

  test "error structs format fallback messages cleanly" do
    assert Exception.message(%CheckDigitError{given: "", corrected: "", isbn13: ""}) ==
             "bad check digit"

    assert Exception.message(%InvalidISBNError{input: nil}) == "not an ISBN"
  end
end
