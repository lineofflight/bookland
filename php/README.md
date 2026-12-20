# Bookland for PHP

Immutable, offline ISBN-10 and ISBN-13 library for PHP 8.2+. Bookland bundles a snapshot of the International ISBN Agency range table for offline validation, hyphenation, and structural decoding, with an explicit JSON loader when you want to supply a newer snapshot without mutating global state.

For live book metadata, edition records, and library catalogue lookups, see [isbn.io](https://isbn.io).

## Installation

```bash
composer require lineofflight/bookland
```

## Usage

```php
<?php

declare(strict_types=1);

use LineOfFlight\Bookland\Bookland;
use LineOfFlight\Bookland\Isbn;

$isbn13 = Bookland::parse('ISBN 0-8044-2957-x'); // "9780804429573"

$isbn = Bookland::decode('ISBN 978-0-14-143951-8');
$isbn->isbn13;                   // "9780141439518"
$isbn->isbn10;                   // "0141439513"
$isbn->hyphenated;               // "978-0-14-143951-8"
$isbn->prefix;                   // "978"
$isbn->group;                    // "0"
$isbn->groupName;                // "English language"
$isbn->registrant;               // "14"
$isbn->publication;              // "143951"
$isbn->checkDigit;               // "8"
$isbn->assigned;                 // true
$isbn->language;                 // "en"
(string) $isbn;                  // "9780141439518"
$isbn->to10(hyphenated: true);   // "0-14-143951-3"

$parsed = Isbn::parse('979-10-375-0000-7');
$parsed->isbn10;                 // null
```

`Isbn` is a `final readonly` value object implementing `Stringable`. Both ISBN-10 and ISBN-13 inputs normalize to canonical 13-digit ISBN-13 values (`isbn10` and `to10()` return `null` for `979` prefixes). Only an ISBN in an assigned range decodes, so `assigned` is always `true` on a decoded `Isbn`.

### Validation and Helpers

```php
Bookland::valid('0-8044-2957-x');             // true
Bookland::valid10('0-8044-2957-x');           // true
Bookland::valid13('9798886451740');           // true
Bookland::valid('979-0-0065-0001-7');         // false, an ISMN
Bookland::validCheckDigit('9790006500017');   // true
Bookland::clean('ISBN-10: 0-8044-2957-x');    // "080442957X"
Bookland::checkDigit10('080442957');          // "X"
Bookland::checkDigit13('978014143951');       // "8"
Bookland::to13('0-8044-2957-x');              // "9780804429573"
Bookland::to10('978-0-8044-2957-3');          // "080442957X"
Bookland::hyphenate('0141439513');            // "0-14-143951-3"
Bookland::language('979-10-375-0000-7');      // "fr"
```

A number is valid only when it has the right check digit and falls in a range the International ISBN Agency has assigned. Unassigned numbers, such as `979-0` ISMNs for printed music, are not ISBNs. Validity therefore depends on the range snapshot: a number in a newly assigned range is invalid until you update the package or load a fresher `ranges.json`. `Bookland::validCheckDigit` checks shape and check digit alone.

`Bookland::to13`, `Bookland::to10`, and `Bookland::decode` return `null` for anything that is not valid.

### Exceptions

`Bookland::parse` and `Isbn::parse` throw one of three exceptions, each extending `BooklandException`:

- `InvalidIsbnException` when the input is not shaped like an ISBN.
- `UnassignedIsbnException` when it is shaped like one but lies outside the assigned ranges.
- `InvalidCheckDigitException` when it is in an assigned range with the wrong check digit. It carries `readonly` `$given`, `$corrected`, and canonical `$isbn13` properties.

Bad check digits are never silently repaired, and a correction is only offered when the corrected number is an ISBN: an unassigned number with a wrong check digit is reported as unassigned.

```php
use LineOfFlight\Bookland\Bookland;
use LineOfFlight\Bookland\InvalidCheckDigitException;
use LineOfFlight\Bookland\UnassignedIsbnException;

try {
    Bookland::parse('0-8044-2957-3');
} catch (InvalidCheckDigitException $e) {
    $e->given;     // "0804429573"
    $e->corrected; // "080442957X"
    $e->isbn13;    // "9780804429573"
}

try {
    Bookland::parse('979-0-0065-0001-7');
} catch (UnassignedIsbnException $e) {
    $e->getMessage(); // "Unassigned ISBN: 979-0-0065-0001-7"
}
```

### Custom Range Snapshots

`Ranges::default()` is lazy-loaded from the bundled `ranges.json` snapshot into a `final readonly` object. Load a custom snapshot from a JSON string or local file without mutating `Ranges::default()`. A `Ranges` value validates, parses, converts, hyphenates, and decodes against its own table, and the `Bookland` functions that depend on ranges take it as an optional second argument:

```php
use LineOfFlight\Bookland\Bookland;
use LineOfFlight\Bookland\Isbn;
use LineOfFlight\Bookland\Ranges;

$ranges = Ranges::fromFile('/path/to/ranges.json');
$ranges->source();
$ranges->serial();
$ranges->date();
$ranges->groups(); // list<Group>, each with prefix, group and name
$ranges->valid('9780141439518');     // also valid10, valid13
$ranges->parse('9780141439518');     // "9780141439518", or throws
$ranges->to13('0141439513');
$ranges->to10('9780141439518');
$ranges->hyphenate('9780141439518');
$ranges->decode('9780141439518');    // ?Isbn
Bookland::valid('9780141439518', $ranges);
Bookland::decode('9780141439518', $ranges);
Isbn::parse('9780141439518', $ranges);
```

## License

[MIT](https://github.com/lineofflight/bookland/blob/main/LICENSE)
