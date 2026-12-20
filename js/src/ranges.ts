import { BooklandError, CheckDigitError, InvalidISBNError, UnassignedISBNError } from "./errors.js";
import {
  checkDigit10Unchecked,
  checkDigit13Unchecked,
  clean,
  isISBN10Shaped,
  isISBN13Shaped,
  language,
} from "./isbn.js";
import { RANGES_DATA } from "./ranges-data.js";

declare class TextDecoder {
  constructor(label?: string, options?: { fatal?: boolean; ignoreBOM?: boolean });
  decode(input?: Uint8Array): string;
}

/**
 * The structure of a valid ISBN. Only an ISBN in an assigned range decodes, so `assigned` is always
 * `true` and `group`, `groupName`, `registrant` and `publication` are always present.
 */
export interface Decoded {
  readonly isbn13: string;
  readonly isbn10: string | null;
  readonly hyphenated: string;
  readonly prefix: "978" | "979";
  readonly group: string | null;
  readonly groupName: string | null;
  readonly registrant: string | null;
  readonly publication: string | null;
  readonly checkDigit: string;
  readonly assigned: boolean;
  readonly language: string | null;
}

interface Rule {
  readonly low: number;
  readonly high: number;
  readonly length: number;
}

/** A registration group in a range snapshot, such as "979", "8" and "United States". */
export interface Group {
  readonly prefix: string;
  readonly group: string;
  readonly name: string;
}

interface GroupEntry {
  readonly name: string;
  readonly rules: readonly Rule[];
}

interface SplitParts {
  readonly prefix: string;
  readonly group: string | null;
  readonly groupName: string | null;
  readonly registrant: string | null;
  readonly publication: string | null;
}

const INTERNAL_TOKEN = Symbol("Ranges");

function isPlainObject(val: unknown): val is Record<string, unknown> {
  return typeof val === "object" && val !== null && !Array.isArray(val);
}

function readMetaString(obj: Record<string, unknown>, key: string): string {
  if (!Object.hasOwn(obj, key)) {
    return "";
  }
  const val = obj[key];
  if (val === undefined || val === null) {
    return "";
  }
  if (typeof val !== "string") {
    throw new BooklandError(`Ranges "${key}" must be a string`);
  }
  return val;
}

function parseRules(rawRules: unknown, context: string): readonly Rule[] {
  if (!Array.isArray(rawRules)) {
    throw new BooklandError(`Ranges for "${context}" must be an array`);
  }
  const rules: Rule[] = [];
  for (const triple of rawRules) {
    if (!Array.isArray(triple) || triple.length !== 3) {
      throw new BooklandError(`Range rule in "${context}" must have 3 integers`);
    }
    const low: unknown = triple[0];
    const high: unknown = triple[1];
    const length: unknown = triple[2];
    if (
      typeof low !== "number" ||
      typeof high !== "number" ||
      typeof length !== "number" ||
      !Number.isInteger(low) ||
      !Number.isInteger(high) ||
      !Number.isInteger(length)
    ) {
      throw new BooklandError(`Range rule in "${context}" must contain only integers`);
    }
    if (low < 0 || high < low || high > 9_999_999 || length < 1 || length > 7) {
      throw new BooklandError(
        `Out-of-bounds range rule [${low},${high},${length}] in "${context}"`,
      );
    }
    rules.push(Object.freeze({ low, high, length }));
  }
  return Object.freeze(rules);
}

function matchPart(rules: readonly Rule[] | undefined, digits: string): string | null {
  if (rules === undefined || rules.length === 0 || digits.length === 0) {
    return null;
  }
  let val = 0;
  for (let i = 0; i < 7; i++) {
    val = val * 10 + (i < digits.length ? digits.charCodeAt(i) - 48 : 0);
  }
  for (const rule of rules) {
    if (val >= rule.low && val <= rule.high) {
      if (rule.length > digits.length) {
        return null;
      }
      return digits.slice(0, rule.length);
    }
  }
  return null;
}

export class Ranges {
  static #defaultInstance: Ranges | null = null;

  readonly #source: string;
  readonly #serial: string;
  readonly #date: string;
  readonly #prefixes: ReadonlyMap<string, readonly Rule[]>;
  readonly #groups: ReadonlyMap<string, GroupEntry>;

  private constructor(
    token: symbol,
    source: string,
    serial: string,
    date: string,
    prefixes: ReadonlyMap<string, readonly Rule[]>,
    groups: ReadonlyMap<string, GroupEntry>,
  ) {
    if (token !== INTERNAL_TOKEN) {
      throw new TypeError("Use Ranges.default() or Ranges.fromJSON() to construct Ranges");
    }
    this.#source = source;
    this.#serial = serial;
    this.#date = date;
    this.#prefixes = prefixes;
    this.#groups = groups;
    Object.freeze(this);
  }

  get source(): string {
    return this.#source;
  }

  get serial(): string {
    return this.#serial;
  }

  get date(): string {
    return this.#date;
  }

  static default(): Ranges {
    if (Ranges.#defaultInstance === null) {
      Ranges.#defaultInstance = Ranges.#fromObject(RANGES_DATA);
    }
    return Ranges.#defaultInstance;
  }

  static fromJSON(json: string | Uint8Array): Ranges {
    let text: string;
    if (typeof json === "string") {
      text = json;
    } else if (json instanceof Uint8Array) {
      try {
        text = new TextDecoder("utf-8", { fatal: true }).decode(json);
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        throw new BooklandError(`Invalid UTF-8 in ranges JSON: ${msg}`);
      }
    } else {
      throw new TypeError("Expected JSON input to be a string or Uint8Array");
    }

    let parsed: unknown;
    try {
      parsed = JSON.parse(text);
    } catch (err) {
      const msg = err instanceof Error ? err.message : String(err);
      throw new BooklandError(`Invalid ranges JSON: ${msg}`);
    }
    return Ranges.#fromObject(parsed);
  }

  static #fromObject(data: unknown): Ranges {
    if (!isPlainObject(data)) {
      throw new BooklandError("Ranges payload must be a JSON object");
    }

    const rawPrefixes = Object.hasOwn(data, "prefixes") ? data.prefixes : undefined;
    const rawGroups = Object.hasOwn(data, "groups") ? data.groups : undefined;
    if (
      !isPlainObject(rawPrefixes) ||
      Object.keys(rawPrefixes).length === 0 ||
      !isPlainObject(rawGroups) ||
      Object.keys(rawGroups).length === 0
    ) {
      throw new BooklandError("Ranges payload must contain non-empty prefixes and groups");
    }

    const source = readMetaString(data, "source");
    const serial = readMetaString(data, "serial");
    const date = readMetaString(data, "date");

    const prefixes = new Map<string, readonly Rule[]>();
    for (const [key, rules] of Object.entries(rawPrefixes)) {
      if (key.length === 0) {
        throw new BooklandError("Prefix key must be non-empty");
      }
      prefixes.set(key, parseRules(rules, key));
    }

    const groups = new Map<string, GroupEntry>();
    for (const [key, entry] of Object.entries(rawGroups)) {
      if (key.length === 0 || !isPlainObject(entry)) {
        throw new BooklandError(`Group "${key}" must be an object`);
      }
      const name = Object.hasOwn(entry, "name") ? entry.name : undefined;
      if (typeof name !== "string") {
        throw new BooklandError(`Group "${key}" name must be a string`);
      }
      const rawRules =
        Object.hasOwn(entry, "ranges") && entry.ranges !== null && entry.ranges !== undefined
          ? entry.ranges
          : [];
      groups.set(key, Object.freeze({ name, rules: parseRules(rawRules, key) }));
    }

    return new Ranges(INTERNAL_TOKEN, source, serial, date, prefixes, groups);
  }

  /** The registration groups, sorted by prefix and then by group as strings. */
  groups(): readonly Group[] {
    const groups = [...this.#groups].map(([key, { name }]) => {
      const [prefix = "", group = ""] = key.split("-", 2);
      return { key, value: Object.freeze({ prefix, group, name }) };
    });
    groups.sort((a, b) => (a.key < b.key ? -1 : 1));
    return Object.freeze(groups.map(({ value }) => value));
  }

  hyphenate(input: string): string {
    const c = clean(input);
    let prefix12: string;
    if (isISBN13Shaped(c)) {
      prefix12 = c.slice(0, 12);
    } else if (isISBN10Shaped(c)) {
      prefix12 = `978${c.slice(0, 9)}`;
    } else {
      return c;
    }

    const parts = this.#splitParts(prefix12);
    if (parts.publication === null) {
      return c;
    }

    const check = c.slice(-1);
    if (c.length === 10) {
      return `${parts.group}-${parts.registrant}-${parts.publication}-${check}`;
    }
    return `${parts.prefix}-${parts.group}-${parts.registrant}-${parts.publication}-${check}`;
  }

  /** Whether the input is a valid ISBN-10: right check digit, in a range this snapshot assigns. */
  valid10(input: string): boolean {
    const c = clean(input);
    return (
      isISBN10Shaped(c) &&
      checkDigit10Unchecked(c.slice(0, 9)) === c.slice(9) &&
      this.#assigned(`978${c.slice(0, 9)}`)
    );
  }

  /** Whether the input is a valid ISBN-13: right check digit, in a range this snapshot assigns. */
  valid13(input: string): boolean {
    const c = clean(input);
    return (
      isISBN13Shaped(c) &&
      checkDigit13Unchecked(c.slice(0, 12)) === c.slice(12) &&
      this.#assigned(c.slice(0, 12))
    );
  }

  /** Whether the input is a valid ISBN: right check digit, in a range this snapshot assigns. */
  valid(input: string): boolean {
    return this.to13(input) !== null;
  }

  /**
   * Cleans the input and returns its canonical ISBN-13. Throws `InvalidISBNError` when it is not
   * shaped like an ISBN, `UnassignedISBNError` when it is outside the ranges this snapshot assigns,
   * and `CheckDigitError` when it is inside one with the wrong check digit, so a correction is
   * always an ISBN.
   */
  parse(input: string): string {
    const c = clean(input);
    if (isISBN13Shaped(c)) {
      const first12 = c.slice(0, 12);
      if (!this.#assigned(first12)) {
        throw new UnassignedISBNError();
      }
      const want = checkDigit13Unchecked(first12);
      if (c.slice(12) !== want) {
        const corrected = `${first12}${want}`;
        throw new CheckDigitError(c, corrected, corrected);
      }
      return c;
    }
    if (isISBN10Shaped(c)) {
      const first9 = c.slice(0, 9);
      const prefix12 = `978${first9}`;
      if (!this.#assigned(prefix12)) {
        throw new UnassignedISBNError();
      }
      const want = checkDigit10Unchecked(first9);
      const isbn13 = `${prefix12}${checkDigit13Unchecked(prefix12)}`;
      if (c.slice(9) !== want) {
        throw new CheckDigitError(c, `${first9}${want}`, isbn13);
      }
      return isbn13;
    }
    throw new InvalidISBNError();
  }

  /** The canonical ISBN-13 of a valid ISBN, or `null`. */
  to13(input: string): string | null {
    try {
      return this.parse(input);
    } catch (err) {
      if (err instanceof BooklandError) {
        return null;
      }
      throw err;
    }
  }

  /** The ISBN-10 of a valid ISBN-10 or `978` ISBN-13, or `null`. */
  to10(input: string): string | null {
    const isbn13 = this.to13(input);
    if (isbn13 === null || !isbn13.startsWith("978")) {
      return null;
    }
    const body9 = isbn13.slice(3, 12);
    return `${body9}${checkDigit10Unchecked(body9)}`;
  }

  /** The structure of a valid ISBN, or `null`. */
  decode(input: string): Decoded | null {
    const isbn13 = this.to13(input);
    if (isbn13 === null) {
      return null;
    }

    const prefix = isbn13.slice(0, 3) as "978" | "979";
    const body9 = isbn13.slice(3, 12);
    const checkDigit = isbn13.slice(12);
    const parts = this.#splitParts(isbn13.slice(0, 12));

    return Object.freeze({
      isbn13,
      isbn10: prefix === "978" ? `${body9}${checkDigit10Unchecked(body9)}` : null,
      hyphenated: `${prefix}-${parts.group}-${parts.registrant}-${parts.publication}-${checkDigit}`,
      prefix,
      group: parts.group,
      groupName: parts.groupName,
      registrant: parts.registrant,
      publication: parts.publication,
      checkDigit,
      assigned: true,
      language: language(isbn13),
    });
  }

  /** Whether the first 12 digits fall in a registrant range, leaving a publication digit. */
  #assigned(prefix12: string): boolean {
    return this.#splitParts(prefix12).publication !== null;
  }

  #splitParts(prefix12: string): SplitParts {
    const prefix = prefix12.slice(0, 3);
    const group = matchPart(this.#prefixes.get(prefix), prefix12.slice(3, 12));
    if (group === null || group.length >= 9) {
      return { prefix, group: null, groupName: null, registrant: null, publication: null };
    }

    const groupEntry = this.#groups.get(`${prefix}-${group}`);
    if (groupEntry === undefined) {
      return { prefix, group: null, groupName: null, registrant: null, publication: null };
    }

    const rest = prefix12.slice(3 + group.length, 12);
    const registrant = matchPart(groupEntry.rules, rest);
    if (registrant === null || registrant.length >= rest.length) {
      return {
        prefix,
        group,
        groupName: groupEntry.name,
        registrant: null,
        publication: null,
      };
    }

    return {
      prefix,
      group,
      groupName: groupEntry.name,
      registrant,
      publication: rest.slice(registrant.length),
    };
  }
}

/** Whether the input is a valid ISBN-10, using the embedded ranges. */
export function valid10(input: string): boolean {
  return Ranges.default().valid10(input);
}

/** Whether the input is a valid 978 or 979 ISBN-13, using the embedded ranges. */
export function valid13(input: string): boolean {
  return Ranges.default().valid13(input);
}

/**
 * Whether the input is a valid ISBN: one with the right check digit, in a range the embedded
 * snapshot assigns. `validCheckDigit` checks shape and check digit alone.
 */
export function valid(input: string): boolean {
  return Ranges.default().valid(input);
}

/** Returns the canonical ISBN-13, or throws as `Ranges.prototype.parse` does. */
export function parse(input: string): string {
  return Ranges.default().parse(input);
}

export function to13(input: string): string | null {
  return Ranges.default().to13(input);
}

export function to10(input: string): string | null {
  return Ranges.default().to10(input);
}

export function hyphenate(input: string): string {
  return Ranges.default().hyphenate(input);
}

export function decode(input: string): Decoded | null {
  return Ranges.default().decode(input);
}
