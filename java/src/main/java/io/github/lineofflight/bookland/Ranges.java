package io.github.lineofflight.bookland;

import java.io.IOException;
import java.io.InputStream;
import java.io.UncheckedIOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;

/**
 * Immutable snapshot of the International ISBN Agency range table, used to hyphenate and decode
 * ISBNs.
 *
 * <p>{@link #defaultRanges()} returns the snapshot embedded in the library. {@link
 * #fromJson(String)} and {@link #fromFile(Path)} load a newer {@code ranges.json} without touching
 * the default. Instances are thread-safe.
 */
public final class Ranges {
  private record Rule(int low, int high, int length) {}

  private record Entry(String name, List<Rule> rules) {}

  private record Parts(String group, String groupName, String registrant, String publication) {
    static final Parts UNASSIGNED = new Parts(null, null, null, null);
  }

  private static final class Default {
    static final Ranges INSTANCE = load();

    private static Ranges load() {
      try (InputStream in = Ranges.class.getResourceAsStream("ranges.json")) {
        if (in == null) {
          throw new IllegalStateException("bookland: embedded ranges.json is missing");
        }
        return fromJson(new String(in.readAllBytes(), StandardCharsets.UTF_8));
      } catch (IOException e) {
        throw new UncheckedIOException("bookland: cannot read embedded ranges.json", e);
      }
    }
  }

  private final String source;
  private final String serial;
  private final String date;
  private final Map<String, List<Rule>> prefixes;
  private final Map<String, Entry> groups;

  private Ranges(
      String source,
      String serial,
      String date,
      Map<String, List<Rule>> prefixes,
      Map<String, Entry> groups) {
    this.source = source;
    this.serial = serial;
    this.date = date;
    this.prefixes = Map.copyOf(prefixes);
    this.groups = Map.copyOf(groups);
  }

  /**
   * Returns the range table embedded in the library, loaded once on first use.
   *
   * @return the embedded range table
   */
  public static Ranges defaultRanges() {
    return Default.INSTANCE;
  }

  /**
   * Parses a {@code ranges.json} payload into a new range table.
   *
   * @param json the {@code ranges.json} contents
   * @return the parsed range table
   * @throws BooklandException if the payload is not a valid range table
   */
  public static Ranges fromJson(String json) {
    Map<String, Object> root = object(Json.parse(json), "root");
    Map<String, List<Rule>> prefixes = new HashMap<>();
    object(root.get("prefixes"), "'prefixes'").forEach((k, v) -> prefixes.put(k, rules(v)));
    Map<String, Entry> groups = new HashMap<>();
    object(root.get("groups"), "'groups'")
        .forEach(
            (k, v) -> {
              Map<String, Object> group = object(v, "group '" + k + "'");
              if (!(group.get("name") instanceof String name)) {
                throw invalid("group '" + k + "' is missing a 'name' string");
              }
              Object ranges = group.get("ranges");
              groups.put(k, new Entry(name, ranges == null ? List.of() : rules(ranges)));
            });
    if (prefixes.isEmpty() || groups.isEmpty()) {
      throw invalid("'prefixes' and 'groups' must not be empty");
    }
    return new Ranges(
        string(root, "source"), string(root, "serial"), string(root, "date"), prefixes, groups);
  }

  /**
   * Reads and parses a {@code ranges.json} file into a new range table.
   *
   * @param path the file to read
   * @return the parsed range table
   * @throws IOException if the file cannot be read
   * @throws BooklandException if the file is not a valid range table
   */
  public static Ranges fromFile(Path path) throws IOException {
    return fromJson(Files.readString(path));
  }

  /**
   * Returns the upstream URL recorded in the snapshot.
   *
   * @return the source URL
   */
  public String source() {
    return source;
  }

  /**
   * Returns the International ISBN Agency message serial recorded in the snapshot.
   *
   * @return the serial
   */
  public String serial() {
    return serial;
  }

  /**
   * Returns the International ISBN Agency message date recorded in the snapshot.
   *
   * @return the date
   */
  public String date() {
    return date;
  }

  /**
   * Returns the registration groups in this snapshot, sorted by prefix and then by group as
   * strings, so {@code 979-10} comes before {@code 979-8}.
   *
   * @return an immutable list of registration groups
   */
  public List<Group> groups() {
    return groups.entrySet().stream()
        .sorted(Map.Entry.comparingByKey())
        .map(
            e -> {
              String[] parts = e.getKey().split("-", 2);
              return new Group(parts[0], parts.length > 1 ? parts[1] : "", e.getValue().name());
            })
        .toList();
  }

  /**
   * Cleans {@code input} and splits an ISBN-13 or ISBN-10 into hyphenated parts using this range
   * table. Unassigned ranges and non-ISBN inputs are returned cleaned and unhyphenated. Does not
   * check the check digit.
   *
   * @param input an ISBN-10 or ISBN-13
   * @return the hyphenated or cleaned input
   */
  public String hyphenate(String input) {
    String c = Bookland.clean(input);
    String first12;
    if (Bookland.isIsbn13Shaped(c)) {
      first12 = c.substring(0, 12);
    } else if (Bookland.isIsbn10Shaped(c)) {
      first12 = "978" + c.substring(0, 9);
    } else {
      return c;
    }
    Parts parts = parts(first12);
    if (parts.publication() == null) {
      return c;
    }
    String hyphenated =
        parts.group() + "-" + parts.registrant() + "-" + parts.publication() + "-"
            + c.charAt(c.length() - 1);
    return c.length() == 10 ? hyphenated : c.substring(0, 3) + "-" + hyphenated;
  }

  /**
   * Parses {@code input} and decodes its canonical ISBN-13 against this range table.
   *
   * @param input an ISBN-10 or ISBN-13
   * @return the decoded ISBN, or empty for non-ISBN inputs and bad check digits
   */
  public Optional<Isbn> decode(String input) {
    String isbn13;
    try {
      isbn13 = Bookland.parse(input);
    } catch (BooklandException e) {
      return Optional.empty();
    }
    String prefix = isbn13.substring(0, 3);
    String checkDigit = isbn13.substring(12);
    String isbn10 =
        prefix.equals("978") ? isbn13.substring(3, 12) + Bookland.checkChar10(isbn13, 3) : null;
    Parts parts = parts(isbn13.substring(0, 12));
    boolean assigned = parts.publication() != null;
    String hyphenated =
        assigned
            ? prefix + "-" + parts.group() + "-" + parts.registrant() + "-" + parts.publication()
                + "-" + checkDigit
            : isbn13;
    return Optional.of(
        new Isbn(
            isbn13,
            isbn10,
            hyphenated,
            prefix,
            parts.group(),
            parts.groupName(),
            parts.registrant(),
            parts.publication(),
            checkDigit,
            assigned,
            Bookland.language(isbn13).orElse(null)));
  }

  private Parts parts(String first12) {
    List<Rule> prefixRules = prefixes.get(first12.substring(0, 3));
    if (prefixRules == null) {
      return Parts.UNASSIGNED;
    }
    String group = match(prefixRules, first12.substring(3));
    Entry entry = group == null ? null : groups.get(first12.substring(0, 3) + "-" + group);
    if (entry == null) {
      return Parts.UNASSIGNED;
    }
    String rest = first12.substring(3 + group.length());
    String registrant = match(entry.rules(), rest);
    if (registrant == null || registrant.length() >= rest.length()) {
      return new Parts(group, entry.name(), null, null);
    }
    return new Parts(group, entry.name(), registrant, rest.substring(registrant.length()));
  }

  // Matches the first seven digits, right-padded with zeros, against rules.
  private static String match(List<Rule> rules, String digits) {
    if (digits.isEmpty()) {
      return null;
    }
    int value = 0;
    for (int i = 0; i < 7; i++) {
      value = value * 10 + (i < digits.length() ? digits.charAt(i) - '0' : 0);
    }
    for (Rule rule : rules) {
      if (value >= rule.low() && value <= rule.high()) {
        return rule.length() <= digits.length() ? digits.substring(0, rule.length()) : null;
      }
    }
    return null;
  }

  private static List<Rule> rules(Object value) {
    if (!(value instanceof List<?> list)) {
      throw invalid("ranges must be an array");
    }
    return list.stream().map(Ranges::rule).toList();
  }

  private static Rule rule(Object value) {
    if (value instanceof List<?> list
        && list.size() == 3
        && list.get(0) instanceof Long low
        && list.get(1) instanceof Long high
        && list.get(2) instanceof Long length
        && low >= 0
        && low <= high
        && high <= 9_999_999
        && length >= 1
        && length <= 7) {
      return new Rule(low.intValue(), high.intValue(), length.intValue());
    }
    throw invalid("invalid range rule " + value);
  }

  @SuppressWarnings("unchecked")
  private static Map<String, Object> object(Object value, String what) {
    if (!(value instanceof Map)) {
      throw invalid(what + " must be an object");
    }
    return (Map<String, Object>) value;
  }

  private static String string(Map<String, Object> root, String key) {
    Object value = root.get(key);
    if (value == null) {
      return "";
    }
    if (!(value instanceof String s)) {
      throw invalid("'" + key + "' must be a string");
    }
    return s;
  }

  private static BooklandException invalid(String message) {
    return new BooklandException("invalid ranges JSON: " + message);
  }
}
