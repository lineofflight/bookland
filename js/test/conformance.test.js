import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { describe, it } from "node:test";
import {
  BooklandError,
  CheckDigitError,
  checkDigit10,
  checkDigit13,
  clean,
  decode,
  hyphenate,
  InvalidISBNError,
  language,
  parse,
  Ranges,
  to10,
  to13,
  UnassignedISBNError,
  valid,
  valid10,
  valid13,
  validCheckDigit,
} from "../dist/index.js";

/**
 * @typedef {{ input: string, expected: string }} StringCase
 * @typedef {{ input: string, expected: string | null }} NullableStringCase
 * @typedef {{ input: string, expected: boolean }} BoolCase
 * @typedef {{
 *   input: string,
 *   status: "valid" | "not_isbn" | "unassigned" | "check_digit",
 *   isbn13?: string,
 *   given?: string,
 *   corrected?: string
 * }} ParseCase
 * @typedef {{
 *   isbn13: string,
 *   isbn10: string | null,
 *   hyphenated: string,
 *   prefix: "978" | "979",
 *   group: string | null,
 *   group_name: string | null,
 *   registrant: string | null,
 *   publication: string | null,
 *   check_digit: string,
 *   assigned: boolean,
 *   language: string | null
 * }} RawDecodedSpec
 * @typedef {{ input: string, expected: RawDecodedSpec | null }} DecodeCase
 * @typedef {{
 *   clean: StringCase[],
 *   check_digit_10: NullableStringCase[],
 *   check_digit_13: NullableStringCase[],
 *   valid_10: BoolCase[],
 *   valid_13: BoolCase[],
 *   valid: BoolCase[],
 *   valid_check_digit: BoolCase[],
 *   parse: ParseCase[],
 *   to_13: NullableStringCase[],
 *   to_10: NullableStringCase[],
 *   hyphenate: StringCase[],
 *   decode: DecodeCase[],
 *   language: NullableStringCase[],
 *   groups: NullableStringCase[]
 * }} ConformanceSuite
 */

const DEFAULT = Ranges.default();

const SPEC_URL = new URL("../../spec/tests.json", import.meta.url);
/** @type {ConformanceSuite} */
const SUITE = JSON.parse(readFileSync(SPEC_URL, "utf8"));

const EXPECTED_SECTIONS = [
  "clean",
  "check_digit_10",
  "check_digit_13",
  "valid_10",
  "valid_13",
  "valid",
  "valid_check_digit",
  "parse",
  "to_13",
  "to_10",
  "hyphenate",
  "decode",
  "language",
  "groups",
];

describe("spec/tests.json conformance suite", () => {
  it("covers all expected sections with non-empty test cases", () => {
    assert.deepStrictEqual(Object.keys(SUITE).sort(), [...EXPECTED_SECTIONS].sort());
    for (const key of /** @type {(keyof ConformanceSuite)[]} */ (EXPECTED_SECTIONS)) {
      assert.ok(SUITE[key].length > 0, `Expected non-empty cases for ${key}`);
    }
  });

  it("passes clean", () => {
    for (const tc of SUITE.clean) {
      assert.strictEqual(clean(tc.input), tc.expected, `clean(${JSON.stringify(tc.input)})`);
    }
  });

  it("passes check_digit_10", () => {
    for (const tc of SUITE.check_digit_10) {
      assert.strictEqual(
        checkDigit10(tc.input),
        tc.expected,
        `checkDigit10(${JSON.stringify(tc.input)})`,
      );
    }
  });

  it("passes check_digit_13", () => {
    for (const tc of SUITE.check_digit_13) {
      assert.strictEqual(
        checkDigit13(tc.input),
        tc.expected,
        `checkDigit13(${JSON.stringify(tc.input)})`,
      );
    }
  });

  it("passes valid_10", () => {
    for (const tc of SUITE.valid_10) {
      assert.strictEqual(valid10(tc.input), tc.expected, `valid10(${JSON.stringify(tc.input)})`);
      assert.strictEqual(DEFAULT.valid10(tc.input), tc.expected);
    }
  });

  it("passes valid_13", () => {
    for (const tc of SUITE.valid_13) {
      assert.strictEqual(valid13(tc.input), tc.expected, `valid13(${JSON.stringify(tc.input)})`);
      assert.strictEqual(DEFAULT.valid13(tc.input), tc.expected);
    }
  });

  it("passes valid", () => {
    for (const tc of SUITE.valid) {
      assert.strictEqual(valid(tc.input), tc.expected, `valid(${JSON.stringify(tc.input)})`);
      assert.strictEqual(DEFAULT.valid(tc.input), tc.expected);
    }
  });

  it("passes valid_check_digit", () => {
    for (const tc of SUITE.valid_check_digit) {
      assert.strictEqual(
        validCheckDigit(tc.input),
        tc.expected,
        `validCheckDigit(${JSON.stringify(tc.input)})`,
      );
    }
  });

  it("passes parse", () => {
    for (const tc of SUITE.parse) {
      if (tc.status === "valid") {
        assert.strictEqual(parse(tc.input), tc.isbn13, `parse(${JSON.stringify(tc.input)})`);
        assert.strictEqual(DEFAULT.parse(tc.input), tc.isbn13);
      } else if (tc.status === "unassigned") {
        for (const fn of [parse, (/** @type {string} */ s) => DEFAULT.parse(s)]) {
          assert.throws(
            () => fn(tc.input),
            (err) =>
              err instanceof UnassignedISBNError &&
              err instanceof BooklandError &&
              !(err instanceof InvalidISBNError),
            `parse(${JSON.stringify(tc.input)}) expected UnassignedISBNError`,
          );
        }
      } else if (tc.status === "not_isbn") {
        assert.throws(
          () => parse(tc.input),
          (err) => err instanceof InvalidISBNError && err instanceof BooklandError,
          `parse(${JSON.stringify(tc.input)}) expected InvalidISBNError`,
        );
      } else if (tc.status === "check_digit") {
        assert.throws(
          () => parse(tc.input),
          (err) => {
            assert.ok(err instanceof CheckDigitError);
            assert.ok(err instanceof BooklandError);
            assert.strictEqual(err.given, tc.given);
            assert.strictEqual(err.corrected, tc.corrected);
            assert.strictEqual(err.isbn13, tc.isbn13);
            assert.ok(err.message.length > 0);
            return true;
          },
          `parse(${JSON.stringify(tc.input)}) expected CheckDigitError`,
        );
      } else {
        assert.fail(`Unknown parse status: ${String(tc.status)}`);
      }
    }
  });

  it("passes to_13", () => {
    for (const tc of SUITE.to_13) {
      assert.strictEqual(to13(tc.input), tc.expected, `to13(${JSON.stringify(tc.input)})`);
      assert.strictEqual(DEFAULT.to13(tc.input), tc.expected);
    }
  });

  it("passes to_10", () => {
    for (const tc of SUITE.to_10) {
      assert.strictEqual(to10(tc.input), tc.expected, `to10(${JSON.stringify(tc.input)})`);
      assert.strictEqual(DEFAULT.to10(tc.input), tc.expected);
    }
  });

  it("passes hyphenate", () => {
    for (const tc of SUITE.hyphenate) {
      assert.strictEqual(
        hyphenate(tc.input),
        tc.expected,
        `hyphenate(${JSON.stringify(tc.input)})`,
      );
      assert.strictEqual(
        Ranges.default().hyphenate(tc.input),
        tc.expected,
        `Ranges.default().hyphenate(${JSON.stringify(tc.input)})`,
      );
    }
  });

  it("passes decode", () => {
    for (const tc of SUITE.decode) {
      const got = decode(tc.input);
      const gotDefault = Ranges.default().decode(tc.input);
      assert.deepStrictEqual(got, gotDefault);

      if (tc.expected === null) {
        assert.strictEqual(got, null, `decode(${JSON.stringify(tc.input)})`);
        continue;
      }

      assert.notStrictEqual(got, null, `decode(${JSON.stringify(tc.input)})`);
      assert.ok(Object.isFrozen(got), "Decoded object must be frozen");
      assert.deepStrictEqual(
        got,
        {
          isbn13: tc.expected.isbn13,
          isbn10: tc.expected.isbn10,
          hyphenated: tc.expected.hyphenated,
          prefix: tc.expected.prefix,
          group: tc.expected.group,
          groupName: tc.expected.group_name,
          registrant: tc.expected.registrant,
          publication: tc.expected.publication,
          checkDigit: tc.expected.check_digit,
          assigned: tc.expected.assigned,
          language: tc.expected.language,
        },
        `decode(${JSON.stringify(tc.input)})`,
      );
    }
  });

  it("passes language", () => {
    for (const tc of SUITE.language) {
      assert.strictEqual(language(tc.input), tc.expected, `language(${JSON.stringify(tc.input)})`);
    }
  });

  it("groups", () => {
    const names = new Map(
      Ranges.default()
        .groups()
        .map((g) => [`${g.prefix}-${g.group}`, g.name]),
    );
    for (const { input, expected } of SUITE.groups) {
      assert.equal(names.get(input) ?? null, expected, `groups ${input}`);
    }
  });
});
