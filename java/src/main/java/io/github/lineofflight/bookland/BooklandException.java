package io.github.lineofflight.bookland;

/** Base class for Bookland errors. Also thrown for an invalid {@code ranges.json} payload. */
public class BooklandException extends RuntimeException {
  private static final long serialVersionUID = 1L;

  /**
   * Creates an exception with a message.
   *
   * @param message the detail message
   */
  public BooklandException(String message) {
    super(message);
  }
}
