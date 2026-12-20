# frozen_string_literal: true

require_relative "test_helper"
require "json"

# rubocop:disable Minitest/MultipleAssertions
class ConformanceTest < Minitest::Test
  SPEC_PATH = File.expand_path("../../spec/tests.json", __dir__)
  SUITE = JSON.parse(File.read(SPEC_PATH, encoding: Encoding::UTF_8)).freeze

  EXPECTED_SECTIONS = %w[
    clean
    check_digit_10
    check_digit_13
    valid_10
    valid_13
    valid
    valid_check_digit
    parse
    to_13
    to_10
    hyphenate
    decode
    language
    groups
  ].freeze

  def test_all_spec_sections_are_covered
    assert_equal EXPECTED_SECTIONS.sort, SUITE.keys.sort
    EXPECTED_SECTIONS.each do |section|
      refute_empty SUITE.fetch(section), "expected non-empty cases for #{section}"
    end
  end

  def test_clean
    SUITE.fetch("clean").each do |tc|
      got = Bookland::ISBN.clean(tc.fetch("input"))

      assert_equal tc.fetch("expected"), got, "clean(#{tc["input"].inspect})"
      assert_predicate got, :frozen?
    end
  end

  def test_check_digit_10
    SUITE.fetch("check_digit_10").each do |tc|
      got = Bookland::ISBN.check_digit_10(tc.fetch("input"))
      expected = tc.fetch("expected")
      if expected.nil?
        assert_nil got, "check_digit_10(#{tc["input"].inspect})"
      else
        assert_equal expected, got, "check_digit_10(#{tc["input"].inspect})"
        assert_predicate got, :frozen?
      end
    end
  end

  def test_check_digit_13
    SUITE.fetch("check_digit_13").each do |tc|
      got = Bookland::ISBN.check_digit_13(tc.fetch("input"))
      expected = tc.fetch("expected")
      if expected.nil?
        assert_nil got, "check_digit_13(#{tc["input"].inspect})"
      else
        assert_equal expected, got, "check_digit_13(#{tc["input"].inspect})"
        assert_predicate got, :frozen?
      end
    end
  end

  def test_valid_10
    SUITE.fetch("valid_10").each do |tc|
      input = tc.fetch("input")
      expected = tc.fetch("expected")

      assert_equal expected, Bookland::ISBN.valid_10?(input), "ISBN.valid_10?(#{input.inspect})"
      assert_equal expected, Bookland::Ranges.default.valid_10?(input), "Ranges#valid_10?(#{input.inspect})"
    end
  end

  def test_valid_13
    SUITE.fetch("valid_13").each do |tc|
      input = tc.fetch("input")
      expected = tc.fetch("expected")

      assert_equal expected, Bookland::ISBN.valid_13?(input), "ISBN.valid_13?(#{input.inspect})"
      assert_equal expected, Bookland::Ranges.default.valid_13?(input), "Ranges#valid_13?(#{input.inspect})"
    end
  end

  def test_valid
    SUITE.fetch("valid").each do |tc|
      input = tc.fetch("input")
      expected = tc.fetch("expected")

      assert_equal expected, Bookland::ISBN.valid?(input), "ISBN.valid?(#{input.inspect})"
      assert_equal expected, Bookland::Ranges.default.valid?(input), "Ranges#valid?(#{input.inspect})"
    end
  end

  def test_valid_check_digit
    SUITE.fetch("valid_check_digit").each do |tc|
      assert_equal tc.fetch("expected"), Bookland::ISBN.valid_check_digit?(tc.fetch("input")),
        "valid_check_digit?(#{tc["input"].inspect})"
    end
  end

  def test_parse
    SUITE.fetch("parse").each do |tc|
      input = tc.fetch("input")
      case tc.fetch("status")
      when "valid"
        [Bookland.parse(input), Bookland::ISBN.parse(input), Bookland::Ranges.default.parse(input)].each do |isbn|
          assert_instance_of Bookland::ISBN, isbn
          assert_equal tc.fetch("isbn13"), isbn.isbn13, "parse(#{input.inspect}).isbn13"
          assert_equal tc.fetch("isbn13"), isbn.to_s, "parse(#{input.inspect}).to_s"
        end
      when "not_isbn"
        assert_raises(Bookland::InvalidISBN, "parse(#{input.inspect})") { Bookland.parse(input) }
        assert_raises(Bookland::InvalidISBN, "ISBN.parse(#{input.inspect})") { Bookland::ISBN.parse(input) }
      when "unassigned"
        assert_raises(Bookland::UnassignedISBN, "parse(#{input.inspect})") { Bookland.parse(input) }
        assert_raises(Bookland::UnassignedISBN, "ISBN.parse(#{input.inspect})") { Bookland::ISBN.parse(input) }
        assert_raises(Bookland::UnassignedISBN, "Ranges#parse(#{input.inspect})") do
          Bookland::Ranges.default.parse(input)
        end
      when "check_digit"
        err = assert_raises(Bookland::InvalidCheckDigit, "parse(#{input.inspect})") { Bookland.parse(input) }
        assert_equal tc.fetch("given"), err.given
        assert_equal tc.fetch("corrected"), err.corrected
        assert_equal tc.fetch("isbn13"), err.isbn13
      else
        flunk "unknown parse status #{tc["status"].inspect}"
      end
    end
  end

  def test_to_13
    SUITE.fetch("to_13").each do |tc|
      input = tc.fetch("input")
      expected = tc.fetch("expected")
      decoded = Bookland::Ranges.default.decode(input)
      if expected.nil?
        assert_nil decoded, "decode(#{input.inspect}) for to_13"
        assert_raises(Bookland::Error) { Bookland.parse(input) }
      else
        assert_equal expected, decoded.to_s, "decode(#{input.inspect}).to_s"
        assert_equal expected, Bookland.parse(input).to_s, "parse(#{input.inspect}).to_s"
      end
    end
  end

  def test_to_10
    SUITE.fetch("to_10").each do |tc|
      input = tc.fetch("input")
      expected = tc.fetch("expected")
      decoded = Bookland::Ranges.default.decode(input)
      if expected.nil?
        assert_nil decoded&.to_10, "decode(#{input.inspect})&.to_10"
      else
        assert_equal expected, decoded.to_10, "decode(#{input.inspect}).to_10"
        assert_equal expected, Bookland.parse(input).to_10, "parse(#{input.inspect}).to_10"
      end
    end
  end

  def test_hyphenate
    SUITE.fetch("hyphenate").each do |tc|
      input = tc.fetch("input")
      expected = tc.fetch("expected")
      got = Bookland::ISBN.hyphenate(input)

      assert_equal expected, got, "ISBN.hyphenate(#{input.inspect})"
      assert_equal expected, Bookland::Ranges.default.hyphenate(input), "Ranges#hyphenate(#{input.inspect})"
      assert_predicate got, :frozen?
    end
  end

  def test_decode
    SUITE.fetch("decode").each do |tc|
      input = tc.fetch("input")
      expected = tc.fetch("expected")
      decoded = Bookland::Ranges.default.decode(input)

      if expected.nil?
        assert_nil decoded, "Ranges#decode(#{input.inspect})"
        assert_raises(Bookland::Error) { Bookland.parse(input) }
      else
        refute_nil decoded, "Ranges#decode(#{input.inspect})"
        assert_equal decoded, Bookland.parse(input)
        assert_decoded_matches(expected, decoded, input)
      end
    end
  end

  def test_language
    SUITE.fetch("language").each do |tc|
      input = tc.fetch("input")
      expected = tc.fetch("expected")
      got = Bookland::ISBN.language(input)
      if expected.nil?
        assert_nil got, "ISBN.language(#{input.inspect})"
      else
        assert_equal expected, got, "ISBN.language(#{input.inspect})"
        assert_predicate got, :frozen?
      end
    end
  end

  def test_groups
    names = Bookland::Ranges.default.groups.to_h { |g| ["#{g.prefix}-#{g.group}", g.name] }

    SUITE.fetch("groups").each do |tc|
      assert_opt_equal tc.fetch("expected"), names[tc.fetch("input")], "groups #{tc["input"]}"
    end
  end

  private

  def assert_decoded_matches(expected, isbn, input)
    assert_equal expected.fetch("isbn13"), isbn.isbn13, "#{input}: isbn13"
    assert_equal expected.fetch("isbn13"), isbn.to_s, "#{input}: to_s"
    if expected.fetch("isbn10").nil?
      assert_nil isbn.to_10, "#{input}: to_10"
    else
      assert_equal expected.fetch("isbn10"), isbn.to_10, "#{input}: to_10"
    end

    assert_equal expected.fetch("hyphenated"), isbn.to_s(hyphenated: true), "#{input}: hyphenated"
    assert_equal expected.fetch("prefix"), isbn.prefix, "#{input}: prefix"
    assert_opt_equal expected.fetch("group"), isbn.group, "#{input}: group"
    assert_opt_equal expected.fetch("group_name"), isbn.group_name, "#{input}: group_name"
    assert_opt_equal expected.fetch("registrant"), isbn.registrant, "#{input}: registrant"
    assert_opt_equal expected.fetch("publication"), isbn.publication, "#{input}: publication"
    assert_equal expected.fetch("check_digit"), isbn.check_digit, "#{input}: check_digit"
    assert_equal expected.fetch("assigned"), isbn.assigned?, "#{input}: assigned?"
    assert_opt_equal expected.fetch("language"), isbn.language, "#{input}: language"
  end

  def assert_opt_equal(expected, actual, msg)
    if expected.nil?
      assert_nil actual, msg
    else
      assert_equal expected, actual, msg
    end
  end
end
# rubocop:enable Minitest/MultipleAssertions
