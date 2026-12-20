package io.github.lineofflight.bookland;

/**
 * Thrown when an input is an ISBN-10 or ISBN-13 inside an assigned range but its check digit is
 * wrong. The correction is therefore always a valid ISBN.
 */
public class InvalidCheckDigitException extends BooklandException {
  private static final long serialVersionUID = 1L;

  /** The cleaned input as given. */
  private final String given;

  /** The input in its original form with the right check digit. */
  private final String corrected;

  /** The canonical ISBN-13 with the right check digit. */
  private final String isbn13;

  /**
   * Creates the exception.
   *
   * @param given the cleaned input as given
   * @param corrected the input in its original 10- or 13-character form with the right check digit
   * @param isbn13 the canonical ISBN-13 with the right check digit
   */
  public InvalidCheckDigitException(String given, String corrected, String isbn13) {
    super(
        "bad check digit: " + given + " should end in " + corrected.charAt(corrected.length() - 1));
    this.given = given;
    this.corrected = corrected;
    this.isbn13 = isbn13;
  }

  /**
   * Returns the cleaned input as given.
   *
   * @return the cleaned input
   */
  public String given() {
    return given;
  }

  /**
   * Returns the input in its original 10- or 13-character form with the right check digit.
   *
   * @return the corrected input
   */
  public String corrected() {
    return corrected;
  }

  /**
   * Returns the canonical ISBN-13 with the right check digit.
   *
   * @return the corrected ISBN-13
   */
  public String isbn13() {
    return isbn13;
  }
}
