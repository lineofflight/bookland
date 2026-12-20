<?php

declare(strict_types=1);

namespace LineOfFlight\Bookland;

use Stringable;

/**
 * A decoded ISBN. Only an ISBN in an assigned range decodes, so on a decoded
 * value `assigned` is always true and only `isbn10` (979 prefixes) and
 * `language` (multilingual groups) can be null.
 */
final readonly class Isbn implements Stringable
{
    /**
     * @param '978'|'979' $prefix
     */
    public function __construct(
        public string $isbn13,
        public ?string $isbn10,
        public string $hyphenated,
        public string $prefix,
        public ?string $group,
        public ?string $groupName,
        public ?string $registrant,
        public ?string $publication,
        public string $checkDigit,
        public bool $assigned,
        public ?string $language,
    ) {}

    /**
     * @throws InvalidIsbnException when the input is not shaped like an ISBN
     * @throws UnassignedIsbnException when it is outside the assigned ranges
     * @throws InvalidCheckDigitException when it is inside one with the wrong check digit
     */
    public static function parse(string $input, ?Ranges $ranges = null): self
    {
        $ranges ??= Ranges::default();
        $decoded = $ranges->decode($ranges->parse($input));
        if ($decoded === null) {
            throw new InvalidIsbnException(sprintf('Invalid ISBN: %s', $input));
        }

        return $decoded;
    }

    public function format(bool $hyphenated = false): string
    {
        return $hyphenated ? $this->hyphenated : $this->isbn13;
    }

    public function to10(bool $hyphenated = false): ?string
    {
        if ($this->isbn10 === null) {
            return null;
        }
        if (!$hyphenated || !$this->assigned) {
            return $this->isbn10;
        }

        return sprintf(
            '%s-%s-%s-%s',
            (string) $this->group,
            (string) $this->registrant,
            (string) $this->publication,
            $this->isbn10[9],
        );
    }

    public function __toString(): string
    {
        return $this->isbn13;
    }
}
