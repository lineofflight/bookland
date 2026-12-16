package io.github.lineofflight.bookland;

import java.util.Optional;

/**
 * Pure ISBN-10 and ISBN-13 operations: cleaning, check digits, validation, parsing, conversion,
 * hyphenation, decoding, and registration-group language inference.
 *
 * <p>Every method is stateless and thread-safe. {@link #hyphenate(String)} and {@link
 * #decode(String)} use the embedded {@link Ranges#defaultRanges()} snapshot.
 */
public final class Bookland {
  private Bookland() {}

  /**
   * Strips a leading {@code ISBN}, {@code ISBN-10}, or {@code ISBN-13} label, removes ASCII and
   * Unicode hyphens, dashes, spaces, tabs, and no-break spaces, and turns lowercase {@code x} into
   * {@code X}. All other characters, including newlines, are left untouched.
   *
   * @param input text to clean
   * @return the cleaned text
   */
  public static String clean(String input) {
    String rest = input.substring(labelEnd(input));
    StringBuilder out = new StringBuilder(rest.length());
    for (int i = 0; i < rest.length(); i++) {
      char ch = rest.charAt(i);
      switch (ch) {
        case '-', ' ', '\t', '\u00A0', '\u2010', '\u2011', '\u2012', '\u2013', '\u2014', '\u2015',
            '\u2212' -> {}
        case 'x' -> out.append('X');
        default -> out.append(ch);
      }
    }
    return out.toString();
  }

  /**
   * Computes the modulo-11 ISBN-10 check character ({@code 0}-{@code 9} or {@code X}).
   *
   * @param first9 exactly nine ASCII digits, not cleaned
   * @return the check character, or empty for any other input
   */
  public static Optional<String> checkDigit10(String first9) {
    if (first9.length() != 9 || !isDigits(first9, 0, 9)) {
      return Optional.empty();
    }
    return Optional.of(String.valueOf(checkChar10(first9, 0)));
  }

  /**
   * Computes the modulo-10 ISBN-13 check digit using weights 1 and 3.
   *
   * @param first12 exactly twelve ASCII digits, not cleaned
   * @return the check digit, or empty for any other input
   */
  public static Optional<String> checkDigit13(String first12) {
    if (first12.length() != 12 || !isDigits(first12, 0, 12)) {
      return Optional.empty();
    }
    return Optional.of(String.valueOf(checkChar13(first12)));
  }

  /**
   * Cleans {@code input} and reports whether it is a valid ISBN-10.
   *
   * @param input text to check
   * @return whether the input is a valid ISBN-10
   */
  public static boolean valid10(String input) {
    return isValid10(clean(input));
  }

  /**
   * Cleans {@code input} and reports whether it is a valid {@code 978} or {@code 979} ISBN-13.
   *
   * @param input text to check
   * @return whether the input is a valid ISBN-13
   */
  public static boolean valid13(String input) {
    return isValid13(clean(input));
  }

  /**
   * Cleans {@code input} and reports whether it is a valid ISBN-10 or ISBN-13.
   *
   * @param input text to check
   * @return whether the input is a valid ISBN
   */
  public static boolean valid(String input) {
    String c = clean(input);
    return isValid10(c) || isValid13(c);
  }

  /**
   * Cleans {@code input} and returns its canonical 13-digit ISBN-13. Bad check digits are never
   * silently fixed.
   *
   * @param input an ISBN-10 or ISBN-13, optionally labelled and hyphenated
   * @return the canonical ISBN-13
   * @throws InvalidCheckDigitException if the input is shaped like an ISBN but its check digit is
   *     wrong
   * @throws InvalidIsbnException if the input is not shaped like an ISBN
   */
  public static String parse(String input) {
    String c = clean(input);
    if (isIsbn13Shaped(c)) {
      String isbn13 = c.substring(0, 12) + checkChar13(c);
      if (!isbn13.equals(c)) {
        throw new InvalidCheckDigitException(c, isbn13, isbn13);
      }
      return c;
    }
    if (isIsbn10Shaped(c)) {
      String corrected = c.substring(0, 9) + checkChar10(c, 0);
      String isbn13 = "978" + c.substring(0, 9);
      isbn13 += checkChar13(isbn13);
      if (!corrected.equals(c)) {
        throw new InvalidCheckDigitException(c, corrected, isbn13);
      }
      return isbn13;
    }
    throw new InvalidIsbnException();
  }

  /**
   * Converts a valid ISBN-10 to its {@code 978} ISBN-13, or returns a valid ISBN-13 cleaned.
   *
   * @param input an ISBN-10 or ISBN-13
   * @return the ISBN-13, or empty for invalid shapes or bad check digits
   */
  public static Optional<String> to13(String input) {
    try {
      return Optional.of(parse(input));
    } catch (BooklandException e) {
      return Optional.empty();
    }
  }

  /**
   * Converts a valid {@code 978} ISBN-13 to its ISBN-10, or returns a valid ISBN-10 cleaned.
   *
   * @param input an ISBN-10 or ISBN-13
   * @return the ISBN-10, or empty for {@code 979} ISBNs, invalid shapes, or bad check digits
   */
  public static Optional<String> to10(String input) {
    String c = clean(input);
    if (isValid10(c)) {
      return Optional.of(c);
    }
    if (isValid13(c) && c.startsWith("978")) {
      return Optional.of(c.substring(3, 12) + checkChar10(c, 3));
    }
    return Optional.empty();
  }

  /**
   * Cleans {@code input} and splits an ISBN-13 or ISBN-10 into hyphenated parts using the embedded
   * range table. Unassigned ranges and non-ISBN inputs are returned cleaned and unhyphenated. Does
   * not check the check digit.
   *
   * @param input an ISBN-10 or ISBN-13
   * @return the hyphenated or cleaned input
   */
  public static String hyphenate(String input) {
    return Ranges.defaultRanges().hyphenate(input);
  }

  /**
   * Parses {@code input} and decodes its canonical ISBN-13 against the embedded range table.
   *
   * @param input an ISBN-10 or ISBN-13
   * @return the decoded ISBN, or empty for non-ISBN inputs and bad check digits
   */
  public static Optional<Isbn> decode(String input) {
    return Ranges.defaultRanges().decode(input);
  }

  /**
   * Cleans {@code input} and returns the ISO 639-1 language code of its single-language
   * registration group. Does not check the check digit.
   *
   * @param input an ISBN-10 or ISBN-13
   * @return the two-letter language code, or empty for non-ISBN inputs and multilingual or
   *     unassigned registration groups
   */
  public static Optional<String> language(String input) {
    String c = clean(input);
    String prefix;
    if (isIsbn13Shaped(c)) {
      prefix = c.substring(0, 6);
    } else if (isIsbn10Shaped(c)) {
      prefix = "978" + c.substring(0, 3);
    } else {
      return Optional.empty();
    }
    for (int len = 6; len >= 4; len--) {
      String code = languageFor(prefix.substring(0, len));
      if (code != null) {
        return Optional.of(code);
      }
    }
    return Optional.empty();
  }

  private static String languageFor(String prefix) {
    return switch (prefix) {
      case "97887" -> "da";
      case "9783" -> "de";
      case "978960", "978618" -> "el";
      case "9780", "9781", "9798" -> "en";
      case "97884", "978950", "978956", "978958", "978959", "978968", "978970", "978987",
          "978607" -> "es";
      case "978951", "978952" -> "fi";
      case "9782", "97910" -> "fr";
      case "978963", "978615" -> "hu";
      case "97888", "97912" -> "it";
      case "9784" -> "ja";
      case "97889", "97911" -> "ko";
      case "97890", "97894" -> "nl";
      case "97882" -> "no";
      case "97883" -> "pl";
      case "97885", "97865", "978972", "978989" -> "pt";
      case "978973", "978606" -> "ro";
      case "97891" -> "sv";
      case "978975", "978605", "978625" -> "tr";
      case "9787", "978957", "978986" -> "zh";
      default -> null;
    };
  }

  // Returns the end of a leading (?i)\A\s*isbn(?:-?1[03])?\s*:? label, or 0 when absent.
  private static int labelEnd(String s) {
    int pos = skipWhitespace(s, 0);
    if (!s.regionMatches(true, pos, "isbn", 0, 4)) {
      return 0;
    }
    pos += 4;
    if (s.startsWith("-10", pos) || s.startsWith("-13", pos)) {
      pos += 3;
    } else if (s.startsWith("10", pos) || s.startsWith("13", pos)) {
      pos += 2;
    }
    pos = skipWhitespace(s, pos);
    if (pos < s.length() && s.charAt(pos) == ':') {
      pos++;
    }
    return pos;
  }

  private static int skipWhitespace(String s, int pos) {
    while (pos < s.length() && " \t\n\f\r".indexOf(s.charAt(pos)) >= 0) {
      pos++;
    }
    return pos;
  }

  static boolean isIsbn13Shaped(String s) {
    return s.length() == 13 && (s.startsWith("978") || s.startsWith("979")) && isDigits(s, 0, 13);
  }

  static boolean isIsbn10Shaped(String s) {
    if (s.length() != 10 || !isDigits(s, 0, 9)) {
      return false;
    }
    char last = s.charAt(9);
    return isDigit(last) || last == 'X';
  }

  private static boolean isValid10(String c) {
    return isIsbn10Shaped(c) && c.charAt(9) == checkChar10(c, 0);
  }

  private static boolean isValid13(String c) {
    return isIsbn13Shaped(c) && c.charAt(12) == checkChar13(c);
  }

  // Check character for the nine digits starting at offset.
  static char checkChar10(String digits, int offset) {
    int sum = 0;
    for (int i = 0; i < 9; i++) {
      sum += (digits.charAt(offset + i) - '0') * (10 - i);
    }
    int check = (11 - sum % 11) % 11;
    return check == 10 ? 'X' : (char) ('0' + check);
  }

  // Check digit for the first twelve digits.
  private static char checkChar13(String digits) {
    int sum = 0;
    for (int i = 0; i < 12; i++) {
      int d = digits.charAt(i) - '0';
      sum += i % 2 == 1 ? d * 3 : d;
    }
    return (char) ('0' + (10 - sum % 10) % 10);
  }

  private static boolean isDigits(String s, int from, int to) {
    for (int i = from; i < to; i++) {
      if (!isDigit(s.charAt(i))) {
        return false;
      }
    }
    return true;
  }

  private static boolean isDigit(char ch) {
    return ch >= '0' && ch <= '9';
  }
}
