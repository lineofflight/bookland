# Bookland for PHP

Zero-dependency, immutable, offline ISBN-10 and ISBN-13 library for PHP 8.2+. Bookland bundles a snapshot of the International ISBN Agency range table for offline hyphenation and structural decoding, with an explicit JSON loader when you want to supply a newer snapshot without mutating global state.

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

`Isbn` is a `final readonly` value object implementing `Stringable`. Both ISBN-10 and ISBN-13 inputs normalize to canonical 13-digit ISBN-13 values (`isbn10` and `to10()` return `null` for `979` prefixes).

### Validation and Helpers

```php
Bookland::valid('0-8044-2957-x');             // true
Bookland::valid10('0-8044-2957-x');           // true
Bookland::valid13('9798886451740');           // true
Bookland::clean('ISBN-10: 0-8044-2957-x');    // "080442957X"
Bookland::checkDigit10('080442957');          // "X"
Bookland::checkDigit13('978014143951');       // "8"
Bookland::to13('0-8044-2957-x');              // "9780804429573"
Bookland::to10('978-0-8044-2957-3');          // "080442957X"
Bookland::hyphenate('0141439513');            // "0-14-143951-3"
Bookland::language('979-10-375-0000-7');      // "fr"
```

### Exceptions

Bad check digits are never silently repaired. `Bookland::parse` and `Isbn::parse` throw `InvalidCheckDigitException` (`extends BooklandException`) with `readonly` `$given`, `$corrected`, and canonical `$isbn13` properties, or `InvalidIsbnException` (`extends BooklandException`) when the input is not shaped like an ISBN:

```php
use LineOfFlight\Bookland\Bookland;
use LineOfFlight\Bookland\InvalidCheckDigitException;

try {
    Bookland::parse('0-8044-2957-3');
} catch (InvalidCheckDigitException $e) {
    $e->given;     // "0804429573"
    $e->corrected; // "080442957X"
    $e->isbn13;    // "9780804429573"
}
```

### Custom Range Snapshots

`Ranges::default()` is lazy-loaded from the bundled `ranges.json` snapshot into a `final readonly` object. Load a custom snapshot from a JSON string or local file without mutating `Ranges::default()`:

```php
use LineOfFlight\Bookland\Bookland;
use LineOfFlight\Bookland\Ranges;

$ranges = Ranges::fromFile('/path/to/ranges.json');
$ranges->source();
$ranges->serial();
$ranges->date();
$ranges->hyphenate('9780141439518');
$ranges->decode('9780141439518'); // ?Isbn
Bookland::decode('9780141439518', $ranges);
```

## Versioning

`lineofflight/bookland` follows SemVer (`v1.1.0+` via root git tags). Refreshes to the bundled International ISBN Agency `ranges.json` snapshot ship as patch version bumps.

## License

MIT.
