package io.github.lineofflight.bookland;

/**
 * Thrown when an input is shaped like an ISBN but lies outside the ranges the International ISBN
 * Agency has assigned, so it is not an ISBN. {@code 979-0} ISMNs for printed music are the common
 * case.
 */
public class UnassignedIsbnException extends BooklandException {
  private static final long serialVersionUID = 1L;

  /** Creates the exception. */
  public UnassignedIsbnException() {
    super("unassigned ISBN");
  }
}
