<?php

declare(strict_types=1);

namespace LineOfFlight\Bookland;

use JsonException;
use stdClass;

final readonly class Ranges
{

    /**
     * @param array<string, list<array{int, int, int}>> $prefixes
     * @param array<string, array{name: string, ranges: list<array{int, int, int}>}> $groups
     */
    private function __construct(
        private string $source,
        private string $serial,
        private string $date,
        private array $prefixes,
        private array $groups,
    ) {}

    public static function default(): self
    {
        /** @var self|null $default */
        static $default = null;

        if ($default === null) {
            $default = self::fromFile(dirname(__DIR__, 2) . '/ranges.json');
        }

        return $default;
    }

    public static function fromFile(string $path): self
    {
        if ($path === '' || !stream_is_local($path) || !is_file($path) || !is_readable($path)) {
            throw new BooklandException(sprintf('Unable to read ranges file: %s', $path));
        }

        $contents = @file_get_contents($path);
        if ($contents === false) {
            throw new BooklandException(sprintf('Unable to read ranges file: %s', $path));
        }

        return self::fromJson($contents);
    }

    public static function fromJson(string $json): self
    {
        try {
            $data = json_decode($json, false, 512, JSON_THROW_ON_ERROR);
        } catch (JsonException $e) {
            throw new BooklandException('Invalid ranges JSON: ' . $e->getMessage(), 0, $e);
        }

        if (!$data instanceof stdClass) {
            throw new BooklandException('Ranges JSON root must be an object');
        }

        $rawPrefixes = $data->prefixes ?? null;
        $rawGroups = $data->groups ?? null;
        if (!$rawPrefixes instanceof stdClass || !$rawGroups instanceof stdClass) {
            throw new BooklandException('Ranges JSON must contain non-empty prefixes and groups objects');
        }

        $prefixVars = get_object_vars($rawPrefixes);
        $groupVars = get_object_vars($rawGroups);
        if ($prefixVars === [] || $groupVars === []) {
            throw new BooklandException('Ranges JSON must contain non-empty prefixes and groups objects');
        }

        $source = self::parseStringField($data, 'source');
        $serial = self::parseStringField($data, 'serial');
        $date = self::parseStringField($data, 'date');

        $prefixes = [];
        foreach ($prefixVars as $rawKey => $rawRules) {
            $key = (string) $rawKey;
            if ($key === '') {
                throw new BooklandException('Prefix key must be a non-empty string');
            }
            $prefixes[$key] = self::parseRules($rawRules, $key);
        }

        $groups = [];
        foreach ($groupVars as $rawKey => $entry) {
            $key = (string) $rawKey;
            if ($key === '') {
                throw new BooklandException('Group key must be a non-empty string');
            }
            if (!$entry instanceof stdClass) {
                throw new BooklandException(sprintf('Group %s must be an object', $key));
            }
            if (!property_exists($entry, 'name') || !is_string($entry->name)) {
                throw new BooklandException(sprintf('Group %s name must be a string', $key));
            }
            $rawRules = property_exists($entry, 'ranges') && $entry->ranges !== null
                ? $entry->ranges
                : [];
            $groups[$key] = [
                'name' => $entry->name,
                'ranges' => self::parseRules($rawRules, $key),
            ];
        }

        return new self(
            source: $source,
            serial: $serial,
            date: $date,
            prefixes: $prefixes,
            groups: $groups,
        );
    }

    public function source(): string
    {
        return $this->source;
    }

    public function serial(): string
    {
        return $this->serial;
    }

    public function date(): string
    {
        return $this->date;
    }

    /**
     * The registration groups, sorted by prefix and then by group as strings,
     * so "979-10" comes before "979-8".
     *
     * @return list<Group>
     */
    public function groups(): array
    {
        $entries = $this->groups;
        ksort($entries, SORT_STRING);

        $groups = [];
        foreach ($entries as $key => $entry) {
            $parts = explode('-', (string) $key, 2);
            $groups[] = new Group($parts[0], $parts[1] ?? '', $entry['name']);
        }

        return $groups;
    }

    public function hyphenate(string $input): string
    {
        $cleaned = Bookland::clean($input);
        if (preg_match('/\A97[89][0-9]{10}\z/', $cleaned) === 1) {
            $prefix12 = substr($cleaned, 0, 12);
        } elseif (preg_match('/\A[0-9]{9}[0-9X]\z/', $cleaned) === 1) {
            $prefix12 = '978' . substr($cleaned, 0, 9);
        } else {
            return $cleaned;
        }

        $parts = $this->splitParts($prefix12);
        if ($parts === null) {
            return $cleaned;
        }

        [$prefix, $group, , $registrant, $publication] = $parts;

        if (strlen($cleaned) === 10) {
            return sprintf('%s-%s-%s-%s', $group, $registrant, $publication, $cleaned[9]);
        }

        return sprintf('%s-%s-%s-%s-%s', $prefix, $group, $registrant, $publication, $cleaned[12]);
    }

    /**
     * Whether the input is a valid ISBN-10: right check digit, in a range
     * this snapshot lists as assigned.
     */
    public function valid10(string $input): bool
    {
        return strlen(Bookland::clean($input)) === 10 && $this->to13($input) !== null;
    }

    /**
     * Whether the input is a valid 978 or 979 ISBN-13: right check digit, in a
     * range this snapshot lists as assigned.
     */
    public function valid13(string $input): bool
    {
        return strlen(Bookland::clean($input)) === 13 && $this->to13($input) !== null;
    }

    /**
     * Whether the input is a valid ISBN-10 or ISBN-13: right check digit, in a
     * range this snapshot lists as assigned.
     */
    public function valid(string $input): bool
    {
        return $this->to13($input) !== null;
    }

    /**
     * Returns the canonical 13-digit ISBN-13.
     *
     * @throws InvalidIsbnException when the input is not shaped like an ISBN
     * @throws UnassignedIsbnException when it is outside the ranges this snapshot lists as assigned
     * @throws InvalidCheckDigitException when it is inside one with the wrong check digit
     */
    public function parse(string $input): string
    {
        $cleaned = Bookland::clean($input);
        $forms = self::forms($cleaned);
        if ($forms === null) {
            throw new InvalidIsbnException(sprintf('Invalid ISBN: %s', $input));
        }

        [$isbn13, $corrected] = $forms;
        if (!$this->assigned(substr($isbn13, 0, 12))) {
            throw new UnassignedIsbnException(sprintf('Unassigned ISBN: %s', $input));
        }
        if ($cleaned !== $corrected) {
            throw new InvalidCheckDigitException(given: $cleaned, corrected: $corrected, isbn13: $isbn13);
        }

        return $isbn13;
    }

    /**
     * The 13-digit ISBN-13 of a valid ISBN-10 or ISBN-13, or null.
     */
    public function to13(string $input): ?string
    {
        $cleaned = Bookland::clean($input);
        $forms = self::forms($cleaned);
        if ($forms === null || $forms[1] !== $cleaned || !$this->assigned(substr($forms[0], 0, 12))) {
            return null;
        }

        return $forms[0];
    }

    /**
     * The 10-character ISBN-10 of a valid ISBN-10 or 978 ISBN-13, or null.
     */
    public function to10(string $input): ?string
    {
        $isbn13 = $this->to13($input);
        if ($isbn13 === null || !str_starts_with($isbn13, '978')) {
            return null;
        }

        $first9 = substr($isbn13, 3, 9);

        return $first9 . Bookland::checkDigit10($first9);
    }

    /**
     * Decodes a valid ISBN, or returns null.
     */
    public function decode(string $input): ?Isbn
    {
        $cleaned = Bookland::clean($input);
        $forms = self::forms($cleaned);
        if ($forms === null || $forms[1] !== $cleaned) {
            return null;
        }

        $isbn13 = $forms[0];
        $parts = $this->splitParts(substr($isbn13, 0, 12));
        if ($parts === null) {
            return null;
        }

        /** @var '978'|'979' $prefix */
        $prefix = $parts[0];
        [, $group, $groupName, $registrant, $publication] = $parts;
        $checkDigit = $isbn13[12];
        $first9 = substr($isbn13, 3, 9);

        return new Isbn(
            isbn13: $isbn13,
            isbn10: $prefix === '978' ? $first9 . Bookland::checkDigit10($first9) : null,
            hyphenated: sprintf('%s-%s-%s-%s-%s', $prefix, $group, $registrant, $publication, $checkDigit),
            prefix: $prefix,
            group: $group,
            groupName: $groupName,
            registrant: $registrant,
            publication: $publication,
            checkDigit: $checkDigit,
            language: Bookland::language($isbn13),
        );
    }

    /**
     * The canonical ISBN-13 of a cleaned ISBN-shaped input and the input with
     * the right check digit, or null when it isn't shaped like an ISBN.
     *
     * @return array{string, string}|null
     */
    private static function forms(string $cleaned): ?array
    {
        if (preg_match('/\A97[89][0-9]{10}\z/', $cleaned) === 1) {
            $prefix12 = substr($cleaned, 0, 12);
            $isbn13 = $prefix12 . Bookland::checkDigit13($prefix12);

            return [$isbn13, $isbn13];
        }

        if (preg_match('/\A[0-9]{9}[0-9X]\z/', $cleaned) === 1) {
            $first9 = substr($cleaned, 0, 9);
            $prefix12 = '978' . $first9;

            return [$prefix12 . Bookland::checkDigit13($prefix12), $first9 . Bookland::checkDigit10($first9)];
        }

        return null;
    }

    /**
     * Whether the first 12 digits of an ISBN-13 fall in a registrant range
     * this snapshot lists, leaving at least one publication digit.
     */
    private function assigned(string $prefix12): bool
    {
        return $this->splitParts($prefix12) !== null;
    }

    /**
     * The prefix, group, group name, registrant and publication of the first
     * 12 digits of an ISBN-13, or null when they are not in an assigned range.
     *
     * @return array{string, string, string, string, string}|null
     */
    private function splitParts(string $prefix12): ?array
    {
        $prefix = substr($prefix12, 0, 3);
        $prefixRules = $this->prefixes[$prefix] ?? null;
        if ($prefixRules === null) {
            return null;
        }

        $group = self::matchPart($prefixRules, substr($prefix12, 3, 9));
        if ($group === null || strlen($group) >= 9) {
            return null;
        }

        $groupEntry = $this->groups[$prefix . '-' . $group] ?? null;
        if ($groupEntry === null) {
            return null;
        }

        $rest = substr($prefix12, 3 + strlen($group), 9 - strlen($group));
        $registrant = self::matchPart($groupEntry['ranges'], $rest);
        if ($registrant === null || strlen($registrant) >= strlen($rest)) {
            return null;
        }

        $publication = substr($rest, strlen($registrant));

        return [$prefix, $group, $groupEntry['name'], $registrant, $publication];
    }

    /**
     * @param list<array{int, int, int}> $rules
     */
    private static function matchPart(array $rules, string $digits): ?string
    {
        if ($rules === [] || $digits === '') {
            return null;
        }

        $len = strlen($digits);
        $val = 0;
        for ($i = 0; $i < 7; $i++) {
            $val *= 10;
            if ($i < $len) {
                $val += ord($digits[$i]) - 48;
            }
        }

        foreach ($rules as [$low, $high, $ruleLength]) {
            if ($val >= $low && $val <= $high) {
                if ($ruleLength > $len) {
                    return null;
                }

                return substr($digits, 0, $ruleLength);
            }
        }

        return null;
    }

    private static function parseStringField(stdClass $data, string $field): string
    {
        if (!property_exists($data, $field) || $data->{$field} === null) {
            return '';
        }

        $value = $data->{$field};
        if (!is_string($value)) {
            throw new BooklandException(sprintf('Ranges %s must be a string', $field));
        }

        return $value;
    }

    /**
     * @return list<array{int, int, int}>
     */
    private static function parseRules(mixed $rawRules, string $context): array
    {
        if (!is_array($rawRules) || !array_is_list($rawRules)) {
            throw new BooklandException(sprintf('Ranges for %s must be a list', $context));
        }

        $rules = [];
        foreach ($rawRules as $triple) {
            if (!is_array($triple) || !array_is_list($triple) || count($triple) !== 3) {
                throw new BooklandException(sprintf('Invalid range rule in %s', $context));
            }

            [$low, $high, $length] = $triple;
            if (!is_int($low) || !is_int($high) || !is_int($length)) {
                throw new BooklandException(sprintf('Range rule in %s must contain 3 integers', $context));
            }

            if ($low < 0 || $high < $low || $high > 9_999_999 || $length < 1 || $length > 7) {
                throw new BooklandException(
                    sprintf('Out-of-bounds range rule [%d, %d, %d] in %s', $low, $high, $length, $context),
                );
            }

            $rules[] = [$low, $high, $length];
        }

        return $rules;
    }
}
