<?php

declare(strict_types=1);

namespace LineOfFlight\Bookland;

final readonly class Bookland
{
    private const LABEL_PATTERN = '/\A[ \t\n\f\r]*isbn(?:-?1[03])?[ \t\n\f\r]*:?/i';

    /** @var list<string> */
    private const STRIP_CHARS = [
        '-',
        ' ',
        "\t",
        "\u{00A0}",
        "\u{2010}",
        "\u{2011}",
        "\u{2012}",
        "\u{2013}",
        "\u{2014}",
        "\u{2015}",
        "\u{2212}",
    ];

    /** @var array<int|string, string> */
    private const LANGUAGE_PREFIXES = [
        '97887' => 'da',
        '9783' => 'de',
        '978960' => 'el',
        '978618' => 'el',
        '9780' => 'en',
        '9781' => 'en',
        '9798' => 'en',
        '97884' => 'es',
        '978950' => 'es',
        '978956' => 'es',
        '978958' => 'es',
        '978959' => 'es',
        '978968' => 'es',
        '978970' => 'es',
        '978987' => 'es',
        '978607' => 'es',
        '978951' => 'fi',
        '978952' => 'fi',
        '9782' => 'fr',
        '97910' => 'fr',
        '978963' => 'hu',
        '978615' => 'hu',
        '97888' => 'it',
        '97912' => 'it',
        '9784' => 'ja',
        '97889' => 'ko',
        '97911' => 'ko',
        '97890' => 'nl',
        '97894' => 'nl',
        '97882' => 'no',
        '97883' => 'pl',
        '97885' => 'pt',
        '97865' => 'pt',
        '978972' => 'pt',
        '978989' => 'pt',
        '978973' => 'ro',
        '978606' => 'ro',
        '97891' => 'sv',
        '978975' => 'tr',
        '978605' => 'tr',
        '978625' => 'tr',
        '9787' => 'zh',
        '978957' => 'zh',
        '978986' => 'zh',
    ];

    private function __construct() {}

    public static function clean(string $input): string
    {
        $withoutLabel = preg_replace(self::LABEL_PATTERN, '', $input, 1) ?? $input;

        return strtr(str_replace(self::STRIP_CHARS, '', $withoutLabel), 'x', 'X');
    }

    public static function checkDigit10(string $first9): ?string
    {
        if (preg_match('/\A[0-9]{9}\z/', $first9) !== 1) {
            return null;
        }

        return self::checkDigit10Unchecked($first9);
    }

    public static function checkDigit13(string $first12): ?string
    {
        if (preg_match('/\A[0-9]{12}\z/', $first12) !== 1) {
            return null;
        }

        return self::checkDigit13Unchecked($first12);
    }

    public static function valid10(string $input): bool
    {
        $cleaned = self::clean($input);

        return self::isIsbn10Shaped($cleaned)
            && self::checkDigit10Unchecked(substr($cleaned, 0, 9)) === $cleaned[9];
    }

    public static function valid13(string $input): bool
    {
        $cleaned = self::clean($input);

        return self::isIsbn13Shaped($cleaned)
            && self::checkDigit13Unchecked(substr($cleaned, 0, 12)) === $cleaned[12];
    }

    public static function valid(string $input): bool
    {
        return self::to13($input) !== null;
    }

    public static function parse(string $input): string
    {
        $cleaned = self::clean($input);

        if (self::isIsbn13Shaped($cleaned)) {
            $first12 = substr($cleaned, 0, 12);
            $expected = self::checkDigit13Unchecked($first12);
            if ($cleaned[12] !== $expected) {
                $corrected = $first12 . $expected;

                throw new InvalidCheckDigitException(
                    given: $cleaned,
                    corrected: $corrected,
                    isbn13: $corrected,
                );
            }

            return $cleaned;
        }

        if (self::isIsbn10Shaped($cleaned)) {
            $first9 = substr($cleaned, 0, 9);
            $expected10 = self::checkDigit10Unchecked($first9);
            $prefix12 = '978' . $first9;
            $isbn13 = $prefix12 . self::checkDigit13Unchecked($prefix12);
            if ($cleaned[9] !== $expected10) {
                $corrected10 = $first9 . $expected10;

                throw new InvalidCheckDigitException(
                    given: $cleaned,
                    corrected: $corrected10,
                    isbn13: $isbn13,
                );
            }

            return $isbn13;
        }

        throw new InvalidIsbnException(sprintf('Invalid ISBN: %s', $input));
    }

    public static function to13(string $input): ?string
    {
        $cleaned = self::clean($input);

        if (self::isIsbn13Shaped($cleaned)) {
            $first12 = substr($cleaned, 0, 12);

            return self::checkDigit13Unchecked($first12) === $cleaned[12] ? $cleaned : null;
        }

        if (self::isIsbn10Shaped($cleaned)) {
            $first9 = substr($cleaned, 0, 9);
            if (self::checkDigit10Unchecked($first9) !== $cleaned[9]) {
                return null;
            }

            $prefix12 = '978' . $first9;

            return $prefix12 . self::checkDigit13Unchecked($prefix12);
        }

        return null;
    }

    public static function to10(string $input): ?string
    {
        $cleaned = self::clean($input);

        if (self::isIsbn10Shaped($cleaned)) {
            return self::checkDigit10Unchecked(substr($cleaned, 0, 9)) === $cleaned[9] ? $cleaned : null;
        }

        if (self::isIsbn13Shaped($cleaned) && str_starts_with($cleaned, '978')) {
            $first12 = substr($cleaned, 0, 12);
            if (self::checkDigit13Unchecked($first12) !== $cleaned[12]) {
                return null;
            }

            $first9 = substr($cleaned, 3, 9);

            return $first9 . self::checkDigit10Unchecked($first9);
        }

        return null;
    }

    public static function hyphenate(string $input, ?Ranges $ranges = null): string
    {
        return ($ranges ?? Ranges::default())->hyphenate($input);
    }

    public static function decode(string $input, ?Ranges $ranges = null): ?Isbn
    {
        return ($ranges ?? Ranges::default())->decode($input);
    }

    public static function language(string $input): ?string
    {
        $cleaned = self::clean($input);

        if (self::isIsbn13Shaped($cleaned)) {
            $prefix12 = substr($cleaned, 0, 12);
        } elseif (self::isIsbn10Shaped($cleaned)) {
            $prefix12 = '978' . substr($cleaned, 0, 9);
        } else {
            return null;
        }

        return self::LANGUAGE_PREFIXES[substr($prefix12, 0, 6)]
            ?? self::LANGUAGE_PREFIXES[substr($prefix12, 0, 5)]
            ?? self::LANGUAGE_PREFIXES[substr($prefix12, 0, 4)]
            ?? null;
    }

    private static function isIsbn10Shaped(string $cleaned): bool
    {
        return preg_match('/\A[0-9]{9}[0-9X]\z/', $cleaned) === 1;
    }

    private static function isIsbn13Shaped(string $cleaned): bool
    {
        return preg_match('/\A97[89][0-9]{10}\z/', $cleaned) === 1;
    }

    private static function checkDigit10Unchecked(string $first9): string
    {
        $sum = 0;
        for ($i = 0; $i < 9; $i++) {
            $sum += (ord($first9[$i]) - 48) * (10 - $i);
        }

        $rem = (11 - ($sum % 11)) % 11;

        return $rem === 10 ? 'X' : (string) $rem;
    }

    private static function checkDigit13Unchecked(string $first12): string
    {
        $sum = 0;
        for ($i = 0; $i < 12; $i++) {
            $digit = ord($first12[$i]) - 48;
            $sum += ($i % 2 === 1) ? $digit * 3 : $digit;
        }

        return (string) ((10 - ($sum % 10)) % 10);
    }
}
