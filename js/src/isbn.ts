import { CheckDigitError, InvalidISBNError } from "./errors.js";

const LABEL_RE = /^[ \t\n\f\r]*isbn(?:-?1[03])?[ \t\n\f\r]*:?/i;
const STRIP_RE = /[- \t\u00a0\u2010-\u2015\u2212]/g;
const DIGITS_9_RE = /^[0-9]{9}$/;
const DIGITS_12_RE = /^[0-9]{12}$/;
const ISBN10_SHAPED_RE = /^[0-9]{9}[0-9X]$/;
const ISBN13_SHAPED_RE = /^97[89][0-9]{10}$/;

const CHECK_CHARS = ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "X"] as const;

const LANGUAGE_PREFIXES: ReadonlyMap<string, string> = new Map([
  ["97887", "da"],
  ["9783", "de"],
  ["978960", "el"],
  ["978618", "el"],
  ["9780", "en"],
  ["9781", "en"],
  ["9798", "en"],
  ["97884", "es"],
  ["978950", "es"],
  ["978956", "es"],
  ["978958", "es"],
  ["978959", "es"],
  ["978968", "es"],
  ["978970", "es"],
  ["978987", "es"],
  ["978607", "es"],
  ["978951", "fi"],
  ["978952", "fi"],
  ["9782", "fr"],
  ["97910", "fr"],
  ["978963", "hu"],
  ["978615", "hu"],
  ["97888", "it"],
  ["97912", "it"],
  ["9784", "ja"],
  ["97889", "ko"],
  ["97911", "ko"],
  ["97890", "nl"],
  ["97894", "nl"],
  ["97882", "no"],
  ["97883", "pl"],
  ["97885", "pt"],
  ["97865", "pt"],
  ["978972", "pt"],
  ["978989", "pt"],
  ["978973", "ro"],
  ["978606", "ro"],
  ["97891", "sv"],
  ["978975", "tr"],
  ["978605", "tr"],
  ["978625", "tr"],
  ["9787", "zh"],
  ["978957", "zh"],
  ["978986", "zh"],
]);

function assertString(value: unknown): asserts value is string {
  if (typeof value !== "string") {
    throw new TypeError("Expected input to be a string");
  }
}

export function isISBN10Shaped(cleaned: string): boolean {
  return ISBN10_SHAPED_RE.test(cleaned);
}

export function isISBN13Shaped(cleaned: string): boolean {
  return ISBN13_SHAPED_RE.test(cleaned);
}

export function checkDigit10Unchecked(first9: string): string {
  let sum = 0;
  for (let i = 0; i < 9; i++) {
    sum += (first9.charCodeAt(i) - 48) * (10 - i);
  }
  const idx = (11 - (sum % 11)) % 11;
  return CHECK_CHARS[idx] ?? "0";
}

export function checkDigit13Unchecked(first12: string): string {
  let sum = 0;
  for (let i = 0; i < 12; i++) {
    const d = first12.charCodeAt(i) - 48;
    sum += (i & 1) === 1 ? d * 3 : d;
  }
  const idx = (10 - (sum % 10)) % 10;
  return CHECK_CHARS[idx] ?? "0";
}

export function clean(input: string): string {
  assertString(input);
  return input.replace(LABEL_RE, "").replace(STRIP_RE, "").replaceAll("x", "X");
}

export function checkDigit10(first9: string): string | null {
  assertString(first9);
  if (!DIGITS_9_RE.test(first9)) {
    return null;
  }
  return checkDigit10Unchecked(first9);
}

export function checkDigit13(first12: string): string | null {
  assertString(first12);
  if (!DIGITS_12_RE.test(first12)) {
    return null;
  }
  return checkDigit13Unchecked(first12);
}

export function valid10(input: string): boolean {
  const c = clean(input);
  return isISBN10Shaped(c) && checkDigit10Unchecked(c.slice(0, 9)) === c.slice(9);
}

export function valid13(input: string): boolean {
  const c = clean(input);
  return isISBN13Shaped(c) && checkDigit13Unchecked(c.slice(0, 12)) === c.slice(12);
}

export function valid(input: string): boolean {
  const c = clean(input);
  if (isISBN13Shaped(c)) {
    return checkDigit13Unchecked(c.slice(0, 12)) === c.slice(12);
  }
  if (isISBN10Shaped(c)) {
    return checkDigit10Unchecked(c.slice(0, 9)) === c.slice(9);
  }
  return false;
}

export function parse(input: string): string {
  const c = clean(input);
  if (isISBN13Shaped(c)) {
    const first12 = c.slice(0, 12);
    const want = checkDigit13Unchecked(first12);
    if (c.slice(12) !== want) {
      const corrected = `${first12}${want}`;
      throw new CheckDigitError(c, corrected, corrected);
    }
    return c;
  }
  if (isISBN10Shaped(c)) {
    const first9 = c.slice(0, 9);
    const want = checkDigit10Unchecked(first9);
    const prefix12 = `978${first9}`;
    const isbn13 = `${prefix12}${checkDigit13Unchecked(prefix12)}`;
    if (c.slice(9) !== want) {
      const corrected = `${first9}${want}`;
      throw new CheckDigitError(c, corrected, isbn13);
    }
    return isbn13;
  }
  throw new InvalidISBNError();
}

export function to13(input: string): string | null {
  const c = clean(input);
  if (isISBN13Shaped(c)) {
    return checkDigit13Unchecked(c.slice(0, 12)) === c.slice(12) ? c : null;
  }
  if (isISBN10Shaped(c)) {
    const first9 = c.slice(0, 9);
    if (checkDigit10Unchecked(first9) !== c.slice(9)) {
      return null;
    }
    const prefix12 = `978${first9}`;
    return `${prefix12}${checkDigit13Unchecked(prefix12)}`;
  }
  return null;
}

export function to10(input: string): string | null {
  const c = clean(input);
  if (isISBN10Shaped(c) && checkDigit10Unchecked(c.slice(0, 9)) === c.slice(9)) {
    return c;
  }
  if (
    isISBN13Shaped(c) &&
    c.startsWith("978") &&
    checkDigit13Unchecked(c.slice(0, 12)) === c.slice(12)
  ) {
    const body9 = c.slice(3, 12);
    return `${body9}${checkDigit10Unchecked(body9)}`;
  }
  return null;
}

export function language(input: string): string | null {
  const c = clean(input);
  let prefix12: string;
  if (isISBN13Shaped(c)) {
    prefix12 = c.slice(0, 12);
  } else if (isISBN10Shaped(c)) {
    prefix12 = `978${c.slice(0, 9)}`;
  } else {
    return null;
  }
  for (let n = 6; n >= 4; n--) {
    const code = LANGUAGE_PREFIXES.get(prefix12.slice(0, n));
    if (code !== undefined) {
      return code;
    }
  }
  return null;
}
