# frozen_string_literal: true

require "json"

module Bookland
  class Ranges
    Rule = Data.define(:low, :high, :length)
    private_constant :Rule

    Group = Data.define(:name, :ranges)
    private_constant :Group

    DEFAULT_PATH = File.expand_path("data/ranges.json", __dir__)
    private_constant :DEFAULT_PATH

    DEFAULT_MUTEX = Thread::Mutex.new
    private_constant :DEFAULT_MUTEX

    POWERS_OF_10 = [1, 10, 100, 1_000, 10_000, 100_000, 1_000_000, 10_000_000].freeze
    private_constant :POWERS_OF_10

    attr_reader :serial, :date, :source

    def self.default
      @default || DEFAULT_MUTEX.synchronize do
        @default ||= from_file(DEFAULT_PATH)
      end
    end

    def self.from_file(path)
      from_json(File.read(path, encoding: Encoding::UTF_8))
    end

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

      prefixes = {}
      raw_prefixes.each do |key, rules|
        raise ArgumentError, "prefix key must be a non-empty String" unless key.is_a?(String) && !key.empty?

        prefixes[-key] = parse_rules(rules, key)
      end
      prefixes.freeze

      groups = {}
      raw_groups.each do |key, entry|
        raise ArgumentError, "group key must be a non-empty String" unless key.is_a?(String) && !key.empty?
        raise ArgumentError, "group #{key} must be an object" unless entry.is_a?(Hash)

        name = entry["name"]
        raise ArgumentError, "group #{key} name must be a String" unless name.is_a?(String)

        raw_rules = entry.key?("ranges") && !entry["ranges"].nil? ? entry["ranges"] : []
        groups[-key] = Group.new(name: -name, ranges: parse_rules(raw_rules, key))
      end
      groups.freeze

      new(source: source, serial: serial, date: date, prefixes: prefixes, groups: groups)
    end

    def self.parse_string_field(data, field)
      val = data[field]
      return "" if val.nil?
      raise ArgumentError, "#{field} must be a String" unless val.is_a?(String)

      -val
    end
    private_class_method :parse_string_field

    def self.parse_rules(raw_rules, context)
      raise ArgumentError, "ranges for #{context} must be an Array" unless raw_rules.is_a?(Array)

      raw_rules.map do |triple|
        unless triple.is_a?(Array) && triple.size == 3 && triple.all?(Integer)
          raise ArgumentError, "invalid rule #{triple.inspect} in #{context}"
        end

        low, high, length = triple
        if low.negative? || high < low || high > 9_999_999 || length < 1 || length > 7
          raise ArgumentError, "out-of-bounds rule #{triple.inspect} in #{context}"
        end

        Rule.new(low: low, high: high, length: length)
      end.freeze
    end
    private_class_method :parse_rules

    private_class_method :new

    def initialize(source:, serial:, date:, prefixes:, groups:)
      @source = source
      @serial = serial
      @date = date
      @prefixes = prefixes
      @groups = groups
      freeze
    end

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

    def decode(input)
      isbn13 = ISBN.send(:canonical_13, input)
      return nil unless isbn13

      decode_canonical(isbn13)
    end

    def ==(other)
      other.is_a?(Ranges) &&
        @source == other.source &&
        @serial == other.serial &&
        @date == other.date &&
        @prefixes == other.send(:prefixes) &&
        @groups == other.send(:groups)
    end
    alias eql? ==

    def hash
      [@source, @serial, @date, @prefixes, @groups].hash
    end

    def inspect
      "#<#{self.class} serial=#{@serial.inspect} date=#{@date.inspect} groups=#{@groups.size}>"
    end

    private

    attr_reader :prefixes, :groups

    def decode_canonical(isbn13)
      prefix, group, group_name, registrant, publication = split_parts(isbn13)
      ISBN.new(
        isbn13: isbn13,
        prefix: prefix,
        group: group,
        group_name: group_name,
        registrant: registrant,
        publication: publication,
        check_digit: -isbn13.byteslice(12, 1)
      )
    end

    def split_parts(isbn13)
      prefix = -isbn13.byteslice(0, 3)
      group = match_part(@prefixes[prefix], isbn13.byteslice(3, 9))
      return [prefix, nil, nil, nil, nil] unless group

      group_entry = @groups["#{prefix}-#{group}"]
      return [prefix, nil, nil, nil, nil] unless group_entry

      rest = isbn13.byteslice(3 + group.bytesize, 9 - group.bytesize)
      registrant = match_part(group_entry.ranges, rest)
      if registrant.nil? || registrant.bytesize >= rest.bytesize
        return [prefix, -group, group_entry.name, nil, nil]
      end

      publication = -rest.byteslice(registrant.bytesize, rest.bytesize - registrant.bytesize)
      [prefix, -group, group_entry.name, -registrant, publication]
    end

    def match_part(rules, digits)
      return nil if rules.nil? || rules.empty? || digits.empty?

      seven = digits.bytesize > 7 ? digits.byteslice(0, 7) : digits
      val = seven.to_i(10) * POWERS_OF_10[7 - seven.bytesize]

      rules.each do |rule|
        next unless val >= rule.low && val <= rule.high
        return nil if rule.length > digits.bytesize

        return digits.byteslice(0, rule.length)
      end

      nil
    end
  end
end
