# Bookland PHP Package

- Target: PHP >= 8.2, zero runtime dependencies, `declare(strict_types=1)`, `final readonly` classes.
- Version: derived by Packagist from root git tags via root `composer.json` (no hardcoded `"version"` field). The next release is `v4.0.0`: `v2` and `v3` root tags already exist from the old Ruby gem.
- Embedded ranges: `Ranges::default()` reads root `../../ranges.json` directly, and root `.gitattributes` keeps `ranges.json` in the Packagist archive.
- API (`LineOfFlight\Bookland`): `Bookland` static facade (`clean`, `checkDigit10`, `checkDigit13`, `validCheckDigit`, `valid10`, `valid13`, `valid`, `parse`, `to13`, `to10`, `hyphenate`, `decode`, `language`), `Isbn` (`parse`, `format`, `to10`, `__toString`), `Ranges` (`default`, `fromJson`, `fromFile`, `source`, `serial`, `date`, `groups`, `valid10`, `valid13`, `valid`, `parse`, `to13`, `to10`, `hyphenate`, `decode`), `Group`, and `BooklandException` (`InvalidIsbnException`, `UnassignedIsbnException`, `InvalidCheckDigitException`).
- Validity: `valid10`, `valid13`, `valid`, `parse`, `to13`, `to10`, and `decode` need the right check digit and an assigned range, and live on `Ranges`; the `Bookland` facade delegates to `Ranges::default()` or an optional `?Ranges` argument. `parse` checks shape, then assignment, then check digit, so a correction is always an ISBN. `validCheckDigit` never consults ranges. A decoded `Isbn` always has `assigned` true.
- Types and style: PSR-4 under `php/src/` and `php/tests/`, checked by PHPStan at `level: max` (`php/phpstan.neon`).
- Commands: `composer validate --strict`, `vendor/bin/phpunit -c php/phpunit.xml.dist`, and `vendor/bin/phpstan analyse -c php/phpstan.neon`.
