# Bookland PHP Package

- Target: PHP >= 8.2, zero runtime dependencies, `declare(strict_types=1)`, `final readonly` classes.
- Version: derived by Packagist from root git tags (`v1.1.0+`) via root `composer.json` (no hardcoded `"version"` field).
- Embedded ranges: `Ranges::default()` reads root `../../ranges.json` directly, and root `.gitattributes` keeps `ranges.json` in the Packagist archive.
- API (`LineOfFlight\Bookland`): `Bookland` static facade (`clean`, `checkDigit10`, `checkDigit13`, `valid10`, `valid13`, `valid`, `parse`, `to13`, `to10`, `hyphenate`, `decode`, `language`), `Isbn` (`parse`, `format`, `to10`, `__toString`), `Ranges` (`default`, `fromJson`, `fromFile`, `source`, `serial`, `date`, `groups`, `hyphenate`, `decode`), `Group`, and `BooklandException` (`InvalidIsbnException`, `InvalidCheckDigitException`).
- Types and style: PSR-4 under `php/src/` and `php/tests/`, checked by PHPStan at `level: max` (`php/phpstan.neon`).
- Commands: `composer validate --strict`, `vendor/bin/phpunit -c php/phpunit.xml.dist`, and `vendor/bin/phpstan analyse -c php/phpstan.neon`.
