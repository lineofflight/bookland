# frozen_string_literal: true

require_relative "test_helper"
require "rbconfig"
require "tmpdir"

# rubocop:disable Minitest/MultipleAssertions
class BooklandTest < Minitest::Test
  ROOT_RANGES_PATH = File.expand_path("../../ranges.json", __dir__)
  EMBEDDED_RANGES_PATH = File.expand_path("../lib/bookland/data/ranges.json", __dir__)

  CUSTOM_RANGES_JSON = <<~JSON
    {
      "source": "https://example.test/ranges.xml",
      "serial": "custom-serial-1",
      "date": "Wed, 16 Dec 2026 12:00:00 UTC",
      "prefixes": {
        "978": [[0, 999999, 1], [6990000, 6999999, 3]]
      },
      "groups": {
        "978-0": {"name": "Custom English", "ranges": [[0, 9999999, 4]]},
        "978-699": {"name": "Custom Group", "ranges": [[0, 9999999, 2]]}
      }
    }
  JSON

  def test_version
    assert_match(/\A5\.\d+\.\d+\z/, Bookland::VERSION)
    assert_predicate Bookland::VERSION, :frozen?
  end

  def test_embedded_ranges_matches_root_byte_for_byte
    root_bytes = File.binread(ROOT_RANGES_PATH)
    embedded_bytes = File.binread(EMBEDDED_RANGES_PATH)

    refute_empty embedded_bytes
    assert_equal root_bytes, embedded_bytes, "ruby/lib/bookland/data/ranges.json is out of sync with root ranges.json"
  end

  def test_isbn_data_define_value_semantics
    assert_operator Bookland::ISBN, :<, Data
    assert_equal %i[isbn13 prefix group group_name registrant publication check_digit], Bookland::ISBN.members

    a = Bookland.parse("978-0-14-143951-8")
    b = Bookland.parse("0141439513")

    assert_equal a, b
    assert_operator a, :eql?, b
    assert_equal a.hash, b.hash
    assert_equal(:found, { a => :found }.fetch(b))

    assert_predicate a, :frozen?
    [a.isbn13, a.prefix, a.group, a.group_name, a.registrant, a.publication, a.check_digit].each do |field|
      assert_predicate field, :frozen?
    end

    case a
    in Bookland::ISBN(prefix: "978", group: "0", registrant: "14", publication: "143951")
      pass
    else
      flunk "expected pattern match on Bookland::ISBN"
    end

    unassigned = a.with(registrant: nil, publication: nil)

    refute_predicate unassigned, :assigned?
    assert_equal "9780141439518", unassigned.to_s(hyphenated: true)
    assert_equal "0141439513", unassigned.to_10(hyphenated: true)
  end

  def test_to_s_and_to_10_formatting
    isbn = Bookland.parse("0-8044-2957-x")

    assert_equal "9780804429573", isbn.to_s
    assert_equal "9780804429573", "#{isbn}"
    assert_equal "978-0-8044-2957-3", isbn.to_s(hyphenated: true)
    assert_equal "080442957X", isbn.to_10
    assert_equal "0-8044-2957-X", isbn.to_10(hyphenated: true)

    isbn_979 = Bookland.parse("979-10-375-0000-7")

    assert_equal "9791037500007", isbn_979.to_s
    assert_equal "979-10-375-0000-7", isbn_979.to_s(hyphenated: true)
    assert_nil isbn_979.to_10
    assert_nil isbn_979.to_10(hyphenated: true)
  end

  def test_error_hierarchy_and_attributes
    assert_operator Bookland::Error, :<, StandardError
    assert_operator Bookland::InvalidISBN, :<, Bookland::Error
    assert_operator Bookland::InvalidCheckDigit, :<, Bookland::Error
    assert_operator Bookland::UnassignedISBN, :<, Bookland::Error
    refute_operator Bookland::UnassignedISBN, :<, Bookland::InvalidISBN

    err = assert_raises(Bookland::InvalidCheckDigit) { Bookland.parse("0-8044-2957-3") }
    assert_kind_of Bookland::Error, err
    assert_equal "0804429573", err.given
    assert_equal "080442957X", err.corrected
    assert_equal "9780804429573", err.isbn13
    assert_predicate err.given, :frozen?
    assert_predicate err.corrected, :frozen?
    assert_predicate err.isbn13, :frozen?
    assert_includes err.message, "0804429573"
    assert_includes err.message, "080442957X"

    # Unassigned registrant, unassigned group, and an unassigned number with a wrong check digit.
    ["9786270000001", "9786990000008", "9790006500018"].each do |input|
      unassigned = assert_raises(Bookland::UnassignedISBN, input) { Bookland.parse(input) }
      assert_includes unassigned.message, input
    end
  end

  def test_ranges_default_is_lazy_loaded_and_deeply_frozen
    lib_dir = File.expand_path("../lib", __dir__)
    script = <<~RUBY
      require "bookland"
      abort "loaded eagerly" unless Bookland::Ranges.instance_variable_get(:@default).nil?
      abort "valid_check_digit? loaded ranges" unless Bookland::ISBN.valid_check_digit?("9780141439518") && Bookland::Ranges.instance_variable_get(:@default).nil?
      abort "language loaded ranges" unless Bookland::ISBN.language("9780141439518") == "en" && Bookland::Ranges.instance_variable_get(:@default).nil?
      r1 = Bookland::Ranges.default
      r2 = Bookland::Ranges.default
      abort "not cached" unless r1.equal?(r2)
      print "ok"
    RUBY

    out = IO.popen([RbConfig.ruby, "-I", lib_dir, "-e", script], &:read)

    assert_equal 0, $?.exitstatus
    assert_equal "ok", out

    default = Bookland::Ranges.default

    refute_empty default.serial
    refute_empty default.date
    refute_empty default.source
    assert_deeply_frozen(default)
  end

  def test_custom_ranges_from_json_and_from_file_do_not_mutate_default
    default_before = Bookland::Ranges.default
    default_serial = default_before.serial

    custom = Bookland::Ranges.from_json(CUSTOM_RANGES_JSON)

    assert_deeply_frozen(custom)
    assert_equal "custom-serial-1", custom.serial
    assert_equal "Wed, 16 Dec 2026 12:00:00 UTC", custom.date
    assert_equal "https://example.test/ranges.xml", custom.source

    assert_equal "978-0-1414-3951-8", custom.hyphenate("9780141439518")
    assert_equal "0-1414-3951-3", Bookland::ISBN.hyphenate("0141439513", ranges: custom)

    parsed_custom = Bookland.parse("9786990000008", ranges: custom)

    assert_predicate parsed_custom, :assigned?
    assert_equal "699", parsed_custom.group
    assert_equal "Custom Group", parsed_custom.group_name
    assert_equal "00", parsed_custom.registrant
    assert_equal "0000", parsed_custom.publication
    assert_equal "978-699-00-0000-8", parsed_custom.to_s(hyphenated: true)
    assert_equal "699-00-0000-7", parsed_custom.to_10(hyphenated: true)
    assert_equal parsed_custom, custom.decode("9786990000008")

    Dir.mktmpdir do |dir|
      path = File.join(dir, "custom_ranges.json")
      File.write(path, CUSTOM_RANGES_JSON)
      from_file = Bookland::Ranges.from_file(path)

      assert_equal custom, from_file
      assert_deeply_frozen(from_file)
    end

    assert_same default_before, Bookland::Ranges.default
    assert_equal default_serial, Bookland::Ranges.default.serial
    assert_equal "978-0-14-143951-8", Bookland::ISBN.hyphenate("9780141439518")
    assert_raises(Bookland::UnassignedISBN) { Bookland.parse("9786990000008") }
  end

  def test_validity_follows_ranges
    custom = Bookland::Ranges.from_json(CUSTOM_RANGES_JSON)

    # 978-3 is assigned in Ranges.default but absent from the custom groups.
    german13 = "9783161484100"
    german10 = "316148410X"

    assert Bookland::ISBN.valid?(german13)
    assert Bookland::ISBN.valid_13?(german13)
    assert Bookland::ISBN.valid_10?(german10)
    assert_equal german10, Bookland.parse(german13).to_10

    refute custom.valid?(german13)
    refute custom.valid?(german10)
    refute custom.valid_13?(german13)
    refute custom.valid_10?(german10)
    refute Bookland::ISBN.valid?(german13, ranges: custom)
    refute Bookland::ISBN.valid_13?(german13, ranges: custom)
    refute Bookland::ISBN.valid_10?(german10, ranges: custom)
    assert_raises(Bookland::UnassignedISBN) { custom.parse(german13) }
    assert_raises(Bookland::UnassignedISBN) { custom.parse(german10) }
    assert_raises(Bookland::UnassignedISBN) { Bookland.parse(german13, ranges: custom) }
    assert_raises(Bookland::UnassignedISBN) { custom.parse("9783161484101") }
    assert_nil custom.decode(german13)
    assert_nil custom.decode(german10)

    assert Bookland::ISBN.valid_check_digit?(german13)
    assert Bookland::ISBN.valid_check_digit?(german10)

    # 978-0 is assigned in both.
    assert custom.valid?("9780141439518")
    assert custom.valid_13?("9780141439518")
    assert custom.valid_10?("0141439513")
    refute custom.valid_10?("9780141439518")
    refute custom.valid_13?("0141439513")
    assert_equal "9780141439518", custom.parse("0141439513").to_s
    assert_equal "0141439513", custom.parse("9780141439518").to_10
    assert_equal custom.parse("0141439513"), custom.decode("9780141439518")

    err = assert_raises(Bookland::InvalidCheckDigit) { custom.parse("9780141439510") }
    assert_equal "9780141439518", err.corrected
    assert_nil custom.decode("9780141439510")
    refute custom.valid?("9780141439510")
  end

  def test_groups
    custom = Bookland::Ranges.from_json(CUSTOM_RANGES_JSON)

    assert_equal(
      [
        Bookland::Group.new(prefix: "978", group: "0", name: "Custom English"),
        Bookland::Group.new(prefix: "978", group: "699", name: "Custom Group"),
      ],
      custom.groups,
    )
    assert_deeply_frozen(custom.groups)

    keys = Bookland::Ranges.default.groups.map { |g| "#{g.prefix}-#{g.group}" }

    assert_equal keys.sort, keys
  end

  def test_invalid_inputs_and_malformed_ranges
    refute Bookland::ISBN.valid?(nil)
    refute Bookland::ISBN.valid_10?(nil)
    refute Bookland::ISBN.valid_13?(nil)
    assert_nil Bookland::ISBN.check_digit_10(nil)
    assert_nil Bookland::ISBN.check_digit_13(nil)
    assert_nil Bookland::ISBN.language(nil)
    assert_nil Bookland::Ranges.default.decode(nil)
    assert_raises(Bookland::InvalidISBN) { Bookland.parse(nil) }
    assert_raises(TypeError) { Bookland::ISBN.clean(nil) }
    assert_raises(TypeError) { Bookland.parse("9780141439518", ranges: nil) }
    assert_raises(TypeError) { Bookland::ISBN.hyphenate("9780141439518", ranges: nil) }
    assert_raises(TypeError) { Bookland::ISBN.valid?("9780141439518", ranges: nil) }
    assert_raises(TypeError) { Bookland::ISBN.valid_10?("0141439513", ranges: nil) }
    assert_raises(TypeError) { Bookland::ISBN.valid_13?("9780141439518", ranges: nil) }
    refute Bookland::ISBN.valid_check_digit?(nil)
    refute Bookland::Ranges.default.valid?(nil)
    assert_raises(Bookland::InvalidISBN) { Bookland::Ranges.default.parse(nil) }

    assert_raises(TypeError) { Bookland::Ranges.from_json(nil) }
    assert_raises(JSON::ParserError) { Bookland::Ranges.from_json("") }
    assert_raises(JSON::ParserError) { Bookland::Ranges.from_json("{not json") }
    [
      "[]",
      "{}",
      '{"prefixes": {}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}',
      '{"prefixes": {"978": [[0,5999999,1]]}, "groups": {}}',
      '{"prefixes": {"978": [[0,5999999]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}',
      '{"prefixes": {"978": [[0,5999999,1,2]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}',
      '{"prefixes": {"978": [[-1,5999999,1]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}',
      '{"prefixes": {"978": [[6000000,5999999,1]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}',
      '{"prefixes": {"978": [[0,10000000,1]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}',
      '{"prefixes": {"978": [[0,5999999,0]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}',
      '{"prefixes": {"978": [[0,5999999,8]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}'
    ].each do |bad_json|
      assert_raises(ArgumentError, "expected ArgumentError for #{bad_json}") do
        Bookland::Ranges.from_json(bad_json)
      end
    end
  end

  def test_concurrent_operations
    custom = Bookland::Ranges.from_json(CUSTOM_RANGES_JSON)
    threads = Array.new(8) do
      Thread.new do
        25.times do
          assert_equal "978-0-14-143951-8", Bookland::ISBN.hyphenate("9780141439518")
          assert_equal "978-0-1414-3951-8", custom.hyphenate("9780141439518")
          assert_equal "080442957X", Bookland.parse("0-8044-2957-x").to_10
          assert_equal "1414", Bookland.parse("9780141439518", ranges: custom).registrant
        end
      end
    end
    threads.each(&:join)
  end

  private

  def assert_deeply_frozen(obj)
    check_deeply_frozen(obj, {}.compare_by_identity)
  end

  def check_deeply_frozen(obj, seen)
    return if obj.nil? || obj.is_a?(Numeric) || obj == true || obj == false
    return if seen.key?(obj)

    seen[obj] = true

    assert_predicate obj, :frozen?, "expected #{obj.class} to be frozen"

    case obj
    when Hash
      obj.each do |k, v|
        check_deeply_frozen(k, seen)
        check_deeply_frozen(v, seen)
      end
    when Array
      obj.each { |item| check_deeply_frozen(item, seen) }
    when Data
      obj.members.each { |m| check_deeply_frozen(obj.public_send(m), seen) }
    else
      obj.instance_variables.each do |ivar|
        check_deeply_frozen(obj.instance_variable_get(ivar), seen)
      end
    end
  end
end
# rubocop:enable Minitest/MultipleAssertions
