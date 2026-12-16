package io.github.lineofflight.bookland;

/**
 * Structural parts and metadata decoded from a valid ISBN.
 *
 * <p>Components documented as nullable are {@code null} when absent.
 *
 * @param isbn13 canonical 13-digit ISBN-13
 * @param isbn10 equivalent ISBN-10 for {@code 978} prefixes; nullable, {@code null} for {@code 979}
 * @param hyphenated hyphenated ISBN-13 when assigned, otherwise plain {@code isbn13}
 * @param prefix GS1 prefix, {@code "978"} or {@code "979"}
 * @param group registration group digits such as {@code "0"} or {@code "627"}; nullable, {@code
 *     null} when the group is unassigned
 * @param groupName International ISBN Agency name of the registration group; nullable, {@code
 *     null} when the group is unassigned
 * @param registrant registrant digits; nullable, {@code null} when the registrant is unassigned
 * @param publication publication digits; nullable, {@code null} when the registrant is unassigned
 * @param checkDigit final check digit of {@code isbn13}
 * @param assigned whether both group and registrant ranges match, leaving at least one publication
 *     digit
 * @param language ISO 639-1 code of a single-language registration group; nullable
 */
public record Isbn(
    String isbn13,
    String isbn10,
    String hyphenated,
    String prefix,
    String group,
    String groupName,
    String registrant,
    String publication,
    String checkDigit,
    boolean assigned,
    String language) {

  /**
   * Returns the canonical 13-digit ISBN-13.
   *
   * @return {@link #isbn13()}
   */
  @Override
  public String toString() {
    return isbn13;
  }
}
