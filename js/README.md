# @lineofflight/bookland

Zero-dependency, immutable, offline ISBN-10 and ISBN-13 library for JavaScript and TypeScript. Runs universally in Node.js, Deno, Bun, browsers, and edge runtimes with an embedded snapshot of the International ISBN Agency range table and a pure JSON loader for custom snapshots without mutating global state.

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

`decode` returns a frozen `Decoded` object (`Object.freeze`) or `null` when the input has an invalid shape or check digit.

### Errors

Bad check digits are never silently repaired. `parse` throws `CheckDigitError` (extending `BooklandError`) with readonly `given`, `corrected`, and canonical `isbn13` properties, or `InvalidISBNError` (extending `BooklandError`) when the input is not shaped like an ISBN:

```ts
import { parse, BooklandError, CheckDigitError, InvalidISBNError } from "@lineofflight/bookland";

try {
  parse("0-8044-2957-3");
} catch (err) {
  if (err instanceof CheckDigitError) {
    err.given; // "0804429573"
    err.corrected; // "080442957X"
    err.isbn13; // "9780804429573"
  } else if (err instanceof InvalidISBNError) {
    // Non-ISBN input
  }
}
```

### Custom Range Snapshots

`Ranges.default()` returns the cached, immutable embedded snapshot. Load a custom `ranges.json` payload (string or `Uint8Array`) via `Ranges.fromJSON` without mutating `Ranges.default()`:

```ts
import { Ranges } from "@lineofflight/bookland";

const ranges = Ranges.fromJSON(rangesJsonString);
ranges.source;
ranges.serial;
ranges.date;
ranges.hyphenate("9780141439518");
ranges.decode("9780141439518");
```

## Versioning

`@lineofflight/bookland` follows plain SemVer (`MAJOR.MINOR.PATCH`). Refreshes to the embedded International ISBN Agency `ranges.json` snapshot ship as patch version bumps.

## License

MIT.
