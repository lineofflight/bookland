# frozen_string_literal: true

module Bookland
  # @rbs skip
  ISBN = Data.define(
    :isbn13,
    :prefix,
    :group,
    :group_name,
    :registrant,
    :publication,
    :check_digit
  )

  class ISBN
    LABEL_RE = /\A[ \t\n\f\r]*isbn(?:-?1[03])?[ \t\n\f\r]*:?/i #: Regexp
    private_constant :LABEL_RE

    STRIP_RE = /[- \t\u00a0\u2010-\u2015\u2212]/ #: Regexp
    private_constant :STRIP_RE

    DIGITS_9_RE = /\A[0-9]{9}\z/ #: Regexp
    private_constant :DIGITS_9_RE

    DIGITS_12_RE = /\A[0-9]{12}\z/ #: Regexp
    private_constant :DIGITS_12_RE

    ISBN10_SHAPED_RE = /\A[0-9]{9}[0-9X]\z/ #: Regexp
    private_constant :ISBN10_SHAPED_RE

    ISBN13_SHAPED_RE = /\A97[89][0-9]{10}\z/ #: Regexp
    private_constant :ISBN13_SHAPED_RE

    CHECK_DIGITS = %w[0 1 2 3 4 5 6 7 8 9 X].freeze #: Array[String]
    private_constant :CHECK_DIGITS

    LANGUAGE_PREFIXES = {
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
    }.freeze #: Hash[String, String]
    private_constant :LANGUAGE_PREFIXES

    #: (String input) -> String
    def self.clean(input)
      str = String.try_convert(input)
      raise TypeError, "no implicit conversion of #{input.class} into String" unless str
      raise ArgumentError, "invalid byte sequence in #{str.encoding}" unless str.valid_encoding?

      str = str.encode(Encoding::UTF_8) if str.encoding != Encoding::UTF_8 && !str.ascii_only?
      -str.sub(LABEL_RE, "").gsub(STRIP_RE, "").tr("x", "X")
    end

    #: (String? first9) -> String?
    def self.check_digit_10(first9)
      str = coerce_valid_string(first9)
      return nil unless str && DIGITS_9_RE.match?(str)

      sum = 0
      9.times do |i|
        byte = str.getbyte(i) #: Integer
        sum += (byte - 48) * (10 - i)
      end
      CHECK_DIGITS.fetch((11 - (sum % 11)) % 11)
    end

    #: (String? first12) -> String?
    def self.check_digit_13(first12)
      str = coerce_valid_string(first12)
      return nil unless str && DIGITS_12_RE.match?(str)

      sum = 0
      12.times do |i|
        byte = str.getbyte(i) #: Integer
        d = byte - 48
        sum += i.odd? ? d * 3 : d
      end
      CHECK_DIGITS.fetch((10 - (sum % 10)) % 10)
    end

    # Whether input is shaped like an ISBN-10 or a 978/979 ISBN-13 and ends in
    # the right check digit. It never consults ranges, so it also accepts
    # numbers the International ISBN Agency has not assigned, such as 979-0
    # ISMNs. Use valid? to check for a real ISBN.
    #: (untyped input) -> bool
    def self.valid_check_digit?(input)
      !canonical_13(input).nil?
    end

    # Whether input is an ISBN-10 with the right check digit, inside a range
    # that ranges lists as assigned.
    #: (untyped input, ?ranges: Ranges) -> bool
    def self.valid_10?(input, ranges: Ranges.default)
      valid?(input, ranges: ranges) && clean(input).bytesize == 10
    end

    # Whether input is a 978/979 ISBN-13 with the right check digit, inside a
    # range that ranges lists as assigned.
    #: (untyped input, ?ranges: Ranges) -> bool
    def self.valid_13?(input, ranges: Ranges.default)
      valid?(input, ranges: ranges) && clean(input).bytesize == 13
    end

    # Whether input is an ISBN-10 or ISBN-13 with the right check digit, inside
    # a range that ranges lists as assigned.
    #: (untyped input, ?ranges: Ranges) -> bool
    def self.valid?(input, ranges: Ranges.default)
      raise TypeError, "ranges must be a Bookland::Ranges" unless ranges.is_a?(Ranges)

      !ranges.decode(input).nil?
    end

    # Raises InvalidISBN when input is not shaped like an ISBN, UnassignedISBN
    # when it is outside the ranges that ranges lists as assigned, and
    # InvalidCheckDigit when it is inside one with the wrong check digit, so a
    # correction is always an ISBN.
    #: (String input, ?ranges: Ranges) -> ISBN
    def self.parse(input, ranges: Ranges.default)
      raise TypeError, "ranges must be a Bookland::Ranges" unless ranges.is_a?(Ranges)

      cleaned = safe_clean(input)
      raise InvalidISBN, "invalid ISBN: #{input.inspect}" unless cleaned

      if isbn13_shaped?(cleaned)
        first12 = cleaned.byteslice(0, 12)
        isbn13 = -"#{first12}#{check_digit_13(first12)}"
        corrected = isbn13
      elsif isbn10_shaped?(cleaned)
        first9 = cleaned.byteslice(0, 9)
        prefix12 = "978#{first9}"
        isbn13 = -"#{prefix12}#{check_digit_13(prefix12)}"
        corrected = -"#{first9}#{check_digit_10(first9)}"
      else
        raise InvalidISBN, "invalid ISBN: #{input.inspect}"
      end

      isbn = ranges.send(:decode_canonical, isbn13) #: ISBN
      raise UnassignedISBN, "unassigned ISBN: #{input.inspect}" unless isbn.assigned?
      raise InvalidCheckDigit.new(given: cleaned, corrected: corrected, isbn13: isbn13) unless cleaned == corrected

      isbn
    end

    #: (String input, ?ranges: Ranges) -> String
    def self.hyphenate(input, ranges: Ranges.default)
      raise TypeError, "ranges must be a Bookland::Ranges" unless ranges.is_a?(Ranges)

      ranges.hyphenate(input)
    end

    #: (String? input) -> String?
    def self.language(input)
      cleaned = safe_clean(input)
      return nil unless cleaned

      as13 =
        if isbn13_shaped?(cleaned)
          cleaned
        elsif isbn10_shaped?(cleaned)
          "978#{cleaned.byteslice(0, 9)}0"
        else
          return nil
        end

      p6 = as13.byteslice(0, 6) #: String
      p5 = as13.byteslice(0, 5) #: String
      p4 = as13.byteslice(0, 4) #: String
      LANGUAGE_PREFIXES[p6] || LANGUAGE_PREFIXES[p5] || LANGUAGE_PREFIXES[p4]
    end

    #: (untyped value) -> String?
    def self.coerce_valid_string(value)
      str = String.try_convert(value)
      return nil unless str && str.valid_encoding?

      str
    end
    private_class_method :coerce_valid_string

    #: (untyped input) -> String?
    def self.safe_clean(input)
      str = coerce_valid_string(input)
      return nil unless str

      clean(str)
    rescue EncodingError
      nil
    end
    private_class_method :safe_clean

    #: (String cleaned) -> bool
    def self.isbn10_shaped?(cleaned)
      ISBN10_SHAPED_RE.match?(cleaned)
    end
    private_class_method :isbn10_shaped?

    #: (String cleaned) -> bool
    def self.isbn13_shaped?(cleaned)
      ISBN13_SHAPED_RE.match?(cleaned)
    end
    private_class_method :isbn13_shaped?

    #: (untyped input) -> String?
    def self.canonical_13(input)
      cleaned = safe_clean(input)
      return nil unless cleaned

      if isbn13_shaped?(cleaned)
        first12 = cleaned.byteslice(0, 12)
        cleaned.byteslice(12, 1) == check_digit_13(first12) ? cleaned : nil
      elsif isbn10_shaped?(cleaned)
        first9 = cleaned.byteslice(0, 9)
        return nil unless cleaned.byteslice(9, 1) == check_digit_10(first9)

        prefix12 = "978#{first9}"
        -"#{prefix12}#{check_digit_13(prefix12)}"
      end
    end
    private_class_method :canonical_13

    # @rbs isbn13: String
    # @rbs prefix: String
    # @rbs group: String?
    # @rbs group_name: String?
    # @rbs registrant: String?
    # @rbs publication: String?
    # @rbs check_digit: String
    # @rbs return: void
    def initialize(isbn13:, prefix:, group:, group_name:, registrant:, publication:, check_digit:)
      super(
        isbn13: -String(isbn13),
        prefix: -String(prefix),
        group: group && -String(group),
        group_name: group_name && -String(group_name),
        registrant: registrant && -String(registrant),
        publication: publication && -String(publication),
        check_digit: -String(check_digit)
      )
    end

    #: (?hyphenated: bool) -> String
    def to_s(hyphenated: false)
      return isbn13 unless hyphenated && assigned?

      -"#{prefix}-#{group}-#{registrant}-#{publication}-#{check_digit}"
    end

    #: (?hyphenated: bool) -> String?
    def to_10(hyphenated: false)
      return nil unless prefix == "978"

      first9 = isbn13.byteslice(3, 9)
      cd10 = self.class.check_digit_10(first9)
      return -"#{first9}#{cd10}" unless hyphenated && assigned?

      -"#{group}-#{registrant}-#{publication}-#{cd10}"
    end

    # Always true for an ISBN that parse or decode returned, since only an ISBN
    # in an assigned range parses.
    #: () -> bool
    def assigned?
      !publication.nil?
    end

    #: () -> String?
    def language
      self.class.language(isbn13)
    end
  end
end
