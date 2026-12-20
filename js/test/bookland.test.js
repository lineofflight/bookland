import assert from "node:assert/strict";
import { readdirSync, readFileSync } from "node:fs";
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
import { RANGES_DATA } from "../dist/ranges-data.js";
import { renderRangesModule } from "../scripts/sync-ranges.mjs";

const CUSTOM_RANGES_JSON = JSON.stringify({
  source: "https://example.test/custom-ranges.xml",
  serial: "custom-serial-001",
  date: "Wed, 16 Dec 2026 00:00:00 UTC",
  prefixes: {
    978: [
      [0, 5999999, 1],
      [6990000, 6999999, 3],
      [9990000, 9999999, 5],
    ],
  },
  groups: {
    "978-0": {
      name: "Custom English",
      ranges: [[0, 9999999, 4]],
    },
    "978-699": {
      name: "Custom Group",
      ranges: [[0, 9999999, 2]],
    },
    "978-99992": {
      name: "Full Length Registrant",
      ranges: [[5000000, 5999999, 4]],
    },
  },
});

describe("ranges sync and universal runtime invariants", () => {
  it("has zero drift between ../ranges.json and src/ranges-data.ts", () => {
    const rootJson = readFileSync(new URL("../../ranges.json", import.meta.url), "utf8");
    const generatedTs = readFileSync(new URL("../src/ranges-data.ts", import.meta.url), "utf8");

    assert.strictEqual(
      generatedTs,
      renderRangesModule(rootJson),
      "src/ranges-data.ts drifted from ../ranges.json; run `npm run sync-ranges`",
    );

    const parsedRoot = JSON.parse(rootJson);
    assert.deepStrictEqual(RANGES_DATA, parsedRoot);

    const def = Ranges.default();
    assert.strictEqual(def.source, parsedRoot.source);
    assert.strictEqual(def.serial, parsedRoot.serial);
    assert.strictEqual(def.date, parsedRoot.date);
  });

  it("contains no Node built-in imports or Node-only globals in src/ or dist/", () => {
    for (const dirRel of ["../src", "../dist"]) {
      const dirUrl = new URL(dirRel, import.meta.url);
      const entries = readdirSync(dirUrl);
      assert.ok(entries.length > 0);
      for (const name of entries) {
        if (!name.endsWith(".ts") && !name.endsWith(".js")) {
          continue;
        }
        const source = readFileSync(new URL(`${dirRel}/${name}`, import.meta.url), "utf8");
        assert.doesNotMatch(source, /\bnode:/, `${dirRel}/${name} must not import node:*`);
        assert.doesNotMatch(source, /\brequire\s*\(/, `${dirRel}/${name} must not use require()`);
        assert.doesNotMatch(
          source,
          /reference\s+types=["']node["']/,
          `${dirRel}/${name} must not reference @types/node`,
        );
      }
    }
  });
});

describe("error hierarchy and readonly properties", () => {
  it("maintains proper instanceof relationships and names", () => {
    const base = new BooklandError("base failure");
    assert.ok(base instanceof Error);
    assert.ok(base instanceof BooklandError);
    assert.strictEqual(base.name, "BooklandError");
    assert.strictEqual(base.message, "base failure");

    const invalid = new InvalidISBNError();
    assert.ok(invalid instanceof Error);
    assert.ok(invalid instanceof BooklandError);
    assert.ok(invalid instanceof InvalidISBNError);
    assert.strictEqual(invalid.name, "InvalidISBNError");
    assert.strictEqual(invalid.message, "not an ISBN");

    const unassigned = new UnassignedISBNError();
    assert.ok(unassigned instanceof Error);
    assert.ok(unassigned instanceof BooklandError);
    assert.ok(unassigned instanceof UnassignedISBNError);
    assert.ok(!(unassigned instanceof InvalidISBNError));
    assert.strictEqual(unassigned.name, "UnassignedISBNError");
    assert.strictEqual(unassigned.message, "unassigned ISBN");

    const checkErr = new CheckDigitError("0804429573", "080442957X", "9780804429573");
    assert.ok(checkErr instanceof Error);
    assert.ok(checkErr instanceof BooklandError);
    assert.ok(checkErr instanceof CheckDigitError);
    assert.strictEqual(checkErr.name, "CheckDigitError");
    assert.strictEqual(checkErr.given, "0804429573");
    assert.strictEqual(checkErr.corrected, "080442957X");
    assert.strictEqual(checkErr.isbn13, "9780804429573");
    assert.match(checkErr.message, /0804429573/);
    assert.match(checkErr.message, /X$/);
    assert.strictEqual(typeof checkErr.stack, "string");
  });

  it("enforces runtime immutability on CheckDigitError properties", () => {
    /** @type {unknown} */
    let caught;
    try {
      parse("0-8044-2957-3");
    } catch (err) {
      caught = err;
    }
    assert.ok(caught instanceof CheckDigitError);
    const errObj = /** @type {Record<string, unknown>} */ (/** @type {unknown} */ (caught));

    assert.throws(() => {
      errObj.given = "mutated";
    }, TypeError);
    assert.throws(() => {
      errObj.corrected = "mutated";
    }, TypeError);
    assert.throws(() => {
      errObj.isbn13 = "mutated";
    }, TypeError);
    assert.throws(() => {
      delete errObj.given;
    }, TypeError);

    assert.strictEqual(caught.given, "0804429573");
    assert.strictEqual(caught.corrected, "080442957X");
    assert.strictEqual(caught.isbn13, "9780804429573");
  });
});

describe("Ranges immutability and custom snapshots", () => {
  it("returns a frozen singleton from Ranges.default() and blocks direct construction", () => {
    const d1 = Ranges.default();
    const d2 = Ranges.default();
    assert.strictEqual(d1, d2);
    assert.ok(Object.isFrozen(d1));
    assert.strictEqual(d1.source, "https://www.isbn-international.org/export_rangemessage.xml");
    assert.ok(d1.serial.length > 0);
    assert.ok(d1.date.length > 0);

    const rawObj = /** @type {Record<string, unknown>} */ (/** @type {unknown} */ (d1));
    assert.throws(() => {
      rawObj.serial = "tampered";
    }, TypeError);
    assert.throws(() => {
      rawObj.extra = 123;
    }, TypeError);

    const RangesCtor = /** @type {new () => unknown} */ (/** @type {unknown} */ (Ranges));
    assert.throws(() => new RangesCtor(), TypeError);
  });

  it("loads custom snapshots from string or Uint8Array without mutating Ranges.default()", () => {
    const defaultBefore = Ranges.default();
    const defaultSerial = defaultBefore.serial;

    const custom = Ranges.fromJSON(CUSTOM_RANGES_JSON);
    assert.ok(Object.isFrozen(custom));
    assert.strictEqual(custom.source, "https://example.test/custom-ranges.xml");
    assert.strictEqual(custom.serial, "custom-serial-001");
    assert.strictEqual(custom.date, "Wed, 16 Dec 2026 00:00:00 UTC");

    // Custom splits 978-0 registrant at length 4; default keeps length 2.
    assert.strictEqual(custom.hyphenate("9780141439518"), "978-0-1414-3951-8");
    assert.strictEqual(custom.hyphenate("0141439513"), "0-1414-3951-3");
    assert.strictEqual(hyphenate("9780141439518"), "978-0-14-143951-8");

    const customDecoded = custom.decode("9780141439518");
    assert.notStrictEqual(customDecoded, null);
    assert.ok(Object.isFrozen(customDecoded));
    assert.strictEqual(customDecoded?.groupName, "Custom English");
    assert.strictEqual(customDecoded?.registrant, "1414");
    assert.strictEqual(customDecoded?.publication, "3951");
    assert.strictEqual(customDecoded?.assigned, true);

    // Custom assigns 978-699, which is unassigned in default ranges.
    const custom699 = custom.decode("9786990000008");
    assert.strictEqual(custom699?.assigned, true);
    assert.strictEqual(custom699?.group, "699");
    assert.strictEqual(custom699?.groupName, "Custom Group");
    assert.strictEqual(custom699?.registrant, "00");
    assert.strictEqual(custom699?.publication, "0000");
    assert.strictEqual(custom699?.hyphenated, "978-699-00-0000-8");

    assert.strictEqual(decode("9786990000008"), null);

    // Prefix rule matches "3", but "978-3" is absent from custom groups.
    assert.strictEqual(custom.decode("9783161484100"), null);

    // 5-digit group 99992 + 4-digit registrant leaves 0 publication digits -> unassigned.
    assert.strictEqual(custom.decode("9789999250009"), null);
    assert.strictEqual(custom.hyphenate("9789999250009"), "9789999250009");

    // Load from Uint8Array and mutate input buffer afterwards.
    const bytes = new TextEncoder().encode(CUSTOM_RANGES_JSON);
    const fromBytes = Ranges.fromJSON(bytes);
    bytes.fill(0x78);
    assert.strictEqual(fromBytes.serial, "custom-serial-001");
    assert.strictEqual(fromBytes.hyphenate("9780141439518"), "978-0-1414-3951-8");

    assert.strictEqual(Ranges.default(), defaultBefore);
    assert.strictEqual(Ranges.default().serial, defaultSerial);
  });

  it("makes validity follow the ranges", () => {
    const custom = Ranges.fromJSON(CUSTOM_RANGES_JSON);

    // 978-3 is assigned in the default ranges but absent from the custom groups.
    const german13 = "9783161484100";
    const german10 = "316148410X";
    assert.ok(valid(german13) && valid13(german13) && valid10(german10));
    assert.strictEqual(parse(german13), german13);
    assert.strictEqual(custom.valid(german13), false);
    assert.strictEqual(custom.valid(german10), false);
    assert.strictEqual(custom.valid13(german13), false);
    assert.strictEqual(custom.valid10(german10), false);
    assert.ok(validCheckDigit(german13) && validCheckDigit(german10));
    assert.throws(() => custom.parse(german13), UnassignedISBNError);
    assert.throws(() => custom.parse(german10), UnassignedISBNError);
    assert.strictEqual(custom.to13(german10), null);
    assert.strictEqual(custom.to10(german13), null);
    assert.strictEqual(custom.decode(german13), null);

    // 978-0 is assigned in both.
    assert.strictEqual(custom.parse("0141439513"), "9780141439518");
    assert.ok(custom.valid("9780141439518"));
    assert.ok(custom.valid13("9780141439518"));
    assert.ok(custom.valid10("0141439513"));
    assert.ok(valid("9780141439518"));
    assert.strictEqual(custom.to13("0141439513"), "9780141439518");
    assert.strictEqual(custom.to10("9780141439518"), "0141439513");
    assert.throws(
      () => custom.parse("9780141439510"),
      (err) => err instanceof CheckDigitError && err.corrected === "9780141439518",
    );

    // A wrong check digit outside the ranges is unassigned: no correction makes it an ISBN.
    assert.throws(() => parse("9790006500018"), UnassignedISBNError);
    assert.throws(() => custom.parse("9783161484109"), UnassignedISBNError);
  });

  it("lists registration groups in order as frozen values", () => {
    const groups = Ranges.fromJSON(CUSTOM_RANGES_JSON).groups();
    assert.deepStrictEqual(groups, [
      { prefix: "978", group: "0", name: "Custom English" },
      { prefix: "978", group: "699", name: "Custom Group" },
      { prefix: "978", group: "99992", name: "Full Length Registrant" },
    ]);
    assert.ok(Object.isFrozen(groups));
    assert.ok(groups.every((g) => Object.isFrozen(g)));

    const keys = Ranges.default()
      .groups()
      .map((g) => `${g.prefix}-${g.group}`);
    assert.deepStrictEqual(keys, [...keys].sort());
  });

  it("freezes Decoded objects against mutation", () => {
    const info = decode("9780141439518");
    assert.notStrictEqual(info, null);
    assert.ok(Object.isFrozen(info));

    const raw = /** @type {Record<string, unknown>} */ (/** @type {unknown} */ (info));
    assert.throws(() => {
      raw.isbn13 = "0000000000000";
    }, TypeError);
    assert.throws(() => {
      raw.added = true;
    }, TypeError);
  });

  it("works safely as callbacks to Array.prototype.map", () => {
    assert.deepStrictEqual(["0141439513", "080442957x"].map(hyphenate), [
      "0-14-143951-3",
      "0-8044-2957-X",
    ]);
    const mapped = ["0141439513"].map(decode);
    assert.strictEqual(mapped[0]?.isbn13, "9780141439518");
  });

  it("rejects malformed ranges JSON and non-string inputs", () => {
    const badPayloads = [
      "",
      "{",
      "[]",
      "null",
      "{}",
      '{"prefixes": {}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}',
      '{"prefixes": {"978": [[0,5999999,1]]}, "groups": {}}',
      '{"prefixes": {"978": [[0,5999999]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}',
      '{"prefixes": {"978": [[0,5999999,1,2]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}',
      '{"prefixes": {"978": [[-1,5999999,1]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}',
      '{"prefixes": {"978": [[6000000,5999999,1]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}',
      '{"prefixes": {"978": [[0,10000000,1]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}',
      '{"prefixes": {"978": [[0,5999999,0]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}',
      '{"prefixes": {"978": [[0,5999999,8]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}',
      '{"prefixes": {"978": [[0,5999999,1.5]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}',
      '{"source": 123, "prefixes": {"978": [[0,5999999,1]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}',
      '{"prefixes": {"978": [[0,5999999,1]]}, "groups": {"978-0": {"name": 42, "ranges": [[0,1999999,2]]}}}',
    ];

    for (const payload of badPayloads) {
      assert.throws(
        () => Ranges.fromJSON(payload),
        BooklandError,
        `Expected BooklandError for payload: ${payload}`,
      );
    }

    assert.throws(() => Ranges.fromJSON(new Uint8Array([0xff, 0xfe])), BooklandError);
    assert.throws(() => Ranges.fromJSON(/** @type {never} */ (null)), TypeError);

    const fns = [
      clean,
      checkDigit10,
      checkDigit13,
      valid10,
      valid13,
      valid,
      validCheckDigit,
      parse,
      to13,
      to10,
      hyphenate,
      decode,
      language,
    ];
    for (const fn of fns) {
      assert.throws(() => fn(/** @type {never} */ (null)), TypeError);
      assert.throws(() => fn(/** @type {never} */ (123)), TypeError);
    }
    assert.throws(() => Ranges.default().valid(/** @type {never} */ (null)), TypeError);
  });
});
