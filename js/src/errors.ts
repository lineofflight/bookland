export class BooklandError extends Error {
  constructor(message?: string) {
    super(message);
    this.name = new.target.name;
  }
}

export class InvalidISBNError extends BooklandError {
  constructor(message = "not an ISBN") {
    super(message);
  }
}

/**
 * The input is shaped like an ISBN but lies outside the ranges the International ISBN Agency has
 * assigned, so it is not an ISBN. `979-0` ISMNs for printed music are the common case.
 */
export class UnassignedISBNError extends BooklandError {
  constructor(message = "unassigned ISBN") {
    super(message);
  }
}

/** The input is in an assigned range, but its final character is not the right check digit. */
export class CheckDigitError extends BooklandError {
  readonly given: string;
  readonly corrected: string;
  readonly isbn13: string;

  constructor(given: string, corrected: string, isbn13: string, message?: string) {
    const g = String(given);
    const c = String(corrected);
    const canonical = String(isbn13);
    super(message ?? `bad check digit: ${g} should end in ${c.slice(-1)}`);
    this.given = g;
    this.corrected = c;
    this.isbn13 = canonical;
    Object.defineProperties(this, {
      given: { value: g, enumerable: true, writable: false, configurable: false },
      corrected: { value: c, enumerable: true, writable: false, configurable: false },
      isbn13: { value: canonical, enumerable: true, writable: false, configurable: false },
    });
  }
}
