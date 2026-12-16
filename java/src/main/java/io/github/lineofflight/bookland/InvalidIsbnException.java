package io.github.lineofflight.bookland;

/** Thrown when an input is not shaped like an ISBN-10 or a {@code 978}/{@code 979} ISBN-13. */
public class InvalidIsbnException extends BooklandException {
  private static final long serialVersionUID = 1L;

  /** Creates the exception. */
  public InvalidIsbnException() {
    super("not an ISBN");
  }
}
