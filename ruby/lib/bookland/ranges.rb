# frozen_string_literal: true

require "json"

module Bookland
  class Ranges
    # @rbs @serial: String
    # @rbs @date: String
    # @rbs @source: String
    # @rbs @prefixes: Hash[String, Array[Rule]]
    # @rbs @groups: Hash[String, GroupEntry]

    # @rbs skip
    Rule = Data.define(:low, :high, :length)
    private_constant :Rule

    # @rbs skip
    GroupEntry = Data.define(:name, :ranges)
    private_constant :GroupEntry

    DEFAULT_PATH = File.expand_path("data/ranges.json", __dir__) #: String
    private_constant :DEFAULT_PATH

    DEFAULT_MUTEX = Thread::Mutex.new #: Thread::Mutex
    private_constant :DEFAULT_MUTEX

    POWERS_OF_10 = [1, 10, 100, 1_000, 10_000, 100_000, 1_000_000, 10_000_000].freeze #: Array[Integer]
    private_constant :POWERS_OF_10

    attr_reader :serial, :date, :source #: String

    #: () -> Ranges
    def self.default
      @default || DEFAULT_MUTEX.synchronize do
        @default ||= from_file(DEFAULT_PATH)
      end
    end

    #: (string | _ToPath path) -> Ranges
    def self.from_file(path)
      from_json(File.read(path, encoding: Encoding::UTF_8))
    end

    #: (String str) -> Ranges
    def self.from_json(str)
      json = String.try_convert(str)
      raise TypeError, "no implicit conversion of #{str.class} into String" unless json

      data = JSON.parse(json)
      raise ArgumentError, "ranges JSON root must be an object" unless data.is_a?(Hash)

      raw_prefixes = data["prefixes"]
      raw_groups = data["groups"]
      unless raw_prefixes.is_a?(Hash) && !raw_prefixes.empty? && raw_groups.is_a?(Hash) && !raw_groups.empty?
        raise ArgumentError, "ranges JSON must contain non-empty prefixes and groups objects"
      end

      source = parse_string_field(data, "source")
      serial = parse_string_field(data, "serial")
      date = parse_string_field(data, "date")

      prefixes = {} #: Hash[String, Array[Rule]]
      raw_prefixes.each do |key, rules|
        raise ArgumentError, "prefix key must be a non-empty String" unless key.is_a?(String) && !key.empty?

        prefixes[-key] = parse_rules(rules, key)
      end
      prefixes.freeze

      groups = {} #: Hash[String, GroupEntry]
      raw_groups.each do |key, entry|
        raise ArgumentError, "group key must be a non-empty String" unless key.is_a?(String) && !key.empty?
        raise ArgumentError, "group #{key} must be an object" unless entry.is_a?(Hash)

        name = entry["name"]
        raise ArgumentError, "group #{key} name must be a String" unless name.is_a?(String)

        raw_rules = if entry.key?("ranges") && !entry["ranges"].nil?
          entry["ranges"]
        else
          [] #: Array[untyped]
        end
        groups[-key] = GroupEntry.new(name: -name, ranges: parse_rules(raw_rules, key))
      end
      groups.freeze

      new(source: source, serial: serial, date: date, prefixes: prefixes, groups: groups)
    end

    #: (Hash[untyped, untyped] data, String field) -> String
    def self.parse_string_field(data, field)
      val = data[field]
      return "" if val.nil?
      raise ArgumentError, "#{field} must be a String" unless val.is_a?(String)

      -val
    end
    private_class_method :parse_string_field

    #: (untyped raw_rules, String context) -> Array[Rule]
    def self.parse_rules(raw_rules, context)
      raise ArgumentError, "ranges for #{context} must be an Array" unless raw_rules.is_a?(Array)

      raw_rules.map do |triple|
        unless triple.is_a?(Array) && triple.size == 3 && triple.all?(Integer)
          raise ArgumentError, "invalid rule #{triple.inspect} in #{context}"
        end

        low, high, length = triple #: [Integer, Integer, Integer]
        if low.negative? || high < low || high > 9_999_999 || length < 1 || length > 7
          raise ArgumentError, "out-of-bounds rule #{triple.inspect} in #{context}"
        end

        Rule.new(low: low, high: high, length: length)
      end.freeze
    end
    private_class_method :parse_rules

    private_class_method :new

    # @rbs source: String
    # @rbs serial: String
    # @rbs date: String
    # @rbs prefixes: Hash[String, Array[Rule]]
    # @rbs groups: Hash[String, GroupEntry]
    # @rbs return: void
    def initialize(source:, serial:, date:, prefixes:, groups:)
      @source = source
      @serial = serial
      @date = date
      @prefixes = prefixes
      @groups = groups
      freeze
    end

    # The registration groups in this snapshot, sorted by prefix and then by
    # group as strings, so "979-10" comes before "979-8".
    #: () -> Array[Group]
    def groups
      @groups.sort.map do |key, entry|
        prefix, group = key.split("-", 2) #: [String, String]
        Group.new(prefix: -prefix, group: -group, name: entry.name)
      end.freeze
    end

    #: (String input) -> String
    def hyphenate(input)
      cleaned = ISBN.clean(input)
      as13 =
        if ISBN.send(:isbn13_shaped?, cleaned)
          cleaned
        elsif ISBN.send(:isbn10_shaped?, cleaned)
          "978#{cleaned.byteslice(0, 9)}0"
        else
          return cleaned
        end

      prefix, group, _group_name, registrant, publication = split_parts(as13)
      return cleaned unless publication

      if cleaned.bytesize == 10
        -"#{group}-#{registrant}-#{publication}-#{cleaned.byteslice(9, 1)}"
      else
        -"#{prefix}-#{group}-#{registrant}-#{publication}-#{cleaned.byteslice(12, 1)}"
      end
    end

    # Whether input is an ISBN-10 or ISBN-13 with the right check digit, inside
    # a range this snapshot lists as assigned.
    #: (untyped input) -> bool
    def valid?(input)
      ISBN.valid?(input, ranges: self)
    end

    #: (untyped input) -> bool
    def valid_10?(input)
      ISBN.valid_10?(input, ranges: self)
    end

    #: (untyped input) -> bool
    def valid_13?(input)
      ISBN.valid_13?(input, ranges: self)
    end

    # Like ISBN.parse, against this snapshot.
    #: (String input) -> ISBN
    def parse(input)
      ISBN.parse(input, ranges: self)
    end

    # The ISBN that parse returns, or nil where parse raises: for invalid
    # shapes, unassigned ranges and wrong check digits.
    #: (String? input) -> ISBN?
    def decode(input)
      isbn13 = ISBN.send(:canonical_13, input) #: String?
      decode_canonical(isbn13) if isbn13
    end

    #: (untyped other) -> bool
    def ==(other)
      other.is_a?(Ranges) &&
        @source == other.source &&
        @serial == other.serial &&
        @date == other.date &&
        @prefixes == other.send(:prefixes) &&
        @groups == other.send(:group_entries)
    end
    alias eql? ==

    #: () -> Integer
    def hash
      [@source, @serial, @date, @prefixes, @groups].hash
    end

    #: () -> String
    def inspect
      "#<#{self.class} serial=#{@serial.inspect} date=#{@date.inspect} groups=#{@groups.size}>"
    end

    private

    attr_reader :prefixes #: Hash[String, Array[Rule]]

    #: () -> Hash[String, GroupEntry]
    def group_entries
      @groups
    end

    # nil when isbn13 is outside the assigned ranges.
    #: (String isbn13) -> ISBN?
    def decode_canonical(isbn13)
      prefix, group, group_name, registrant, publication = split_parts(isbn13)
      return unless group && group_name && registrant && publication

      check_digit = isbn13.byteslice(12, 1) #: String
      ISBN.new(
        isbn13: isbn13,
        prefix: prefix,
        group: group,
        group_name: group_name,
        registrant: registrant,
        publication: publication,
        check_digit: -check_digit
      )
    end

    #: (String isbn13) -> [String, String?, String?, String?, String?]
    def split_parts(isbn13)
      raw_prefix = isbn13.byteslice(0, 3) #: String
      prefix = -raw_prefix
      group = match_part(@prefixes[prefix], isbn13.byteslice(3, 9))
      return [prefix, nil, nil, nil, nil] unless group

      group_entry = @groups["#{prefix}-#{group}"]
      return [prefix, nil, nil, nil, nil] unless group_entry

      rest = isbn13.byteslice(3 + group.bytesize, 9 - group.bytesize) #: String
      registrant = match_part(group_entry.ranges, rest)
      if registrant.nil? || registrant.bytesize >= rest.bytesize
        return [prefix, -group, group_entry.name, nil, nil]
      end

      raw_pub = rest.byteslice(registrant.bytesize, rest.bytesize - registrant.bytesize) #: String
      [prefix, -group, group_entry.name, -registrant, -raw_pub]
    end

    #: (Array[Rule]? rules, String? digits) -> String?
    def match_part(rules, digits)
      return nil if rules.nil? || rules.empty? || digits.nil? || digits.empty?

      seven = (digits.bytesize > 7 ? digits.byteslice(0, 7) : digits) #: String
      val = seven.to_i(10) * POWERS_OF_10.fetch(7 - seven.bytesize)

      rules.each do |rule|
        next unless val >= rule.low && val <= rule.high
        return nil if rule.length > digits.bytesize

        return digits.byteslice(0, rule.length)
      end

      nil
    end
  end
end
