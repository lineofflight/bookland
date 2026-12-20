# @lineofflight/bookland

Immutable, offline ISBN-10 and ISBN-13 library for JavaScript and TypeScript. Runs universally in Node.js, Deno, Bun, browsers, and edge runtimes with an embedded snapshot of the International ISBN Agency range table and a pure JSON loader for custom snapshots without mutating global state.

For live book metadata, edition records, and library catalogue lookups, see [isbn.io](https://isbn.io).

## Installation

```bash
npm install @lineofflight/bookland
```

## Usage

```ts
import {
  clean,
  checkDigit10,
  checkDigit13,
  valid,
  valid10,
  valid13,
  validCheckDigit,
  parse,
  to10,
  to13,
  hyphenate,
  decode,
  language,
} from "@lineofflight/bookland";

clean("ISBN-13: 978-0-14-143951-8"); // "9780141439518"
checkDigit10("080442957"); // "X"
checkDigit13("978014143951"); // "8"

valid("0-8044-2957-x"); // true
valid10("0-8044-2957-x"); // true
valid13("979-10-375-0000-7"); // true
valid("979-0-0065-0001-7"); // false, an ISMN
validCheckDigit("979-0-0065-0001-7"); // true

parse("0-8044-2957-x"); // "9780804429573"
to13("0-8044-2957-x"); // "9780804429573"
to10("978-0-8044-2957-3"); // "080442957X"
to10("979-8-88645-174-0"); // null

hyphenate("9780141439518"); // "978-0-14-143951-8"
hyphenate("0141439513"); // "0-14-143951-3"
language("979-10-375-0000-7"); // "fr"

const info = decode("0-14-143951-3");
// {
//   isbn13: "9780141439518",
//   isbn10: "0141439513",
//   hyphenated: "978-0-14-143951-8",
//   prefix: "978",
//   group: "0",
//   groupName: "English language",
//   registrant: "14",
//   publication: "143951",
//   checkDigit: "8",
//   assigned: true,
//   language: "en"
// }
```

`decode` returns a frozen `Decoded` object (`Object.freeze`) or `null` when the input is not a valid ISBN. `assigned` is always `true` for a decoded ISBN.

### Validation

A number is valid only when it has the right check digit and falls in a range the International ISBN Agency has assigned. Unassigned numbers, such as `979-0` ISMNs for printed music, are not ISBNs. Validity therefore depends on the range snapshot: a number in a newly assigned range is invalid until you update the package or load a fresher `ranges.json`. `validCheckDigit` checks shape and check digit alone.

`valid`, `valid10`, `valid13`, `parse`, `to13`, `to10`, and `decode` all follow this rule.

### Errors

Bad check digits are never silently repaired. `parse` throws one of three errors, each extending `BooklandError`:

- `InvalidISBNError` when the input is not shaped like an ISBN.
- `UnassignedISBNError` when it is shaped like one but lies outside the assigned ranges, whatever its check digit.
- `CheckDigitError` when it is in an assigned range with the wrong check digit, with readonly `given`, `corrected`, and canonical `isbn13` properties. The correction is always a valid ISBN.

```ts
import {
  parse,
  CheckDigitError,
  InvalidISBNError,
  UnassignedISBNError,
} from "@lineofflight/bookland";

try {
  parse("0-8044-2957-3");
} catch (err) {
  if (err instanceof CheckDigitError) {
    err.given; // "0804429573"
    err.corrected; // "080442957X"
    err.isbn13; // "9780804429573"
  } else if (err instanceof UnassignedISBNError) {
    // ISBN-shaped, but in no assigned range
  } else if (err instanceof InvalidISBNError) {
    // Non-ISBN input
  }
}

parse("979-0-0065-0001-7"); // throws UnassignedISBNError
```

### Custom Range Snapshots

`Ranges.default()` returns the cached, immutable embedded snapshot. Load a custom `ranges.json` payload (string or `Uint8Array`) via `Ranges.fromJSON` without mutating `Ranges.default()`. A `Ranges` value has its own `valid`, `valid10`, `valid13`, `parse`, `to13`, `to10`, `hyphenate`, and `decode`, which use its table in place of the embedded one:

```ts
import { Ranges } from "@lineofflight/bookland";

const ranges = Ranges.fromJSON(rangesJsonString);
ranges.source;
ranges.serial;
ranges.date;
ranges.groups(); // [{ prefix: "978", group: "0", name: "English language" }, ...]
ranges.valid("9780141439518"); // true when this snapshot assigns the range
ranges.parse("9780141439518"); // "9780141439518", or throws as parse does
ranges.to10("9780141439518");
ranges.hyphenate("9780141439518");
ranges.decode("9780141439518");
```

## License

[MIT](https://github.com/lineofflight/bookland/blob/main/LICENSE)
