<?php

declare(strict_types=1);

namespace LineOfFlight\Bookland\Tests;

use LineOfFlight\Bookland\Bookland;
use LineOfFlight\Bookland\InvalidCheckDigitException;
use LineOfFlight\Bookland\InvalidIsbnException;
use LineOfFlight\Bookland\Ranges;
use LineOfFlight\Bookland\UnassignedIsbnException;
use PHPUnit\Framework\TestCase;

final class ConformanceTest extends TestCase
{
    private const EXPECTED_SECTIONS = [
        'clean',
        'check_digit_10',
        'check_digit_13',
        'valid_10',
        'valid_13',
        'valid',
        'valid_check_digit',
        'parse',
        'to_13',
        'to_10',
        'hyphenate',
        'decode',
        'language',
        'groups',
    ];

    /** @var array<string, list<array<string, mixed>>>|null */
    private static ?array $suite = null;

    /**
     * @return array<string, list<array<string, mixed>>>
     */
    private static function suite(): array
    {
        if (self::$suite !== null) {
            return self::$suite;
        }

        $path = dirname(__DIR__, 2) . '/spec/tests.json';
        $raw = file_get_contents($path);
        self::assertIsString($raw, 'Failed to read spec/tests.json');

        $decoded = json_decode($raw, true, 512, JSON_THROW_ON_ERROR);
        self::assertIsArray($decoded);

        /** @var array<string, list<array<string, mixed>>> $typed */
        $typed = $decoded;
        self::$suite = $typed;

        return self::$suite;
    }

    public function testSuiteCoversAllExpectedSections(): void
    {
        $keys = array_keys(self::suite());
        sort($keys);

        $expected = self::EXPECTED_SECTIONS;
        sort($expected);

        self::assertSame($expected, $keys);
    }

    public function testClean(): void
    {
        foreach (self::suite()['clean'] as $idx => $case) {
            $input = self::stringField($case, 'input');
            $expected = self::stringField($case, 'expected');
            self::assertSame($expected, Bookland::clean($input), sprintf('clean[%d] (%s)', $idx, json_encode($input)));
        }
    }

    public function testCheckDigit10(): void
    {
        foreach (self::suite()['check_digit_10'] as $idx => $case) {
            $input = self::stringField($case, 'input');
            $expected = self::nullableStringField($case, 'expected');
            self::assertSame(
                $expected,
                Bookland::checkDigit10($input),
                sprintf('check_digit_10[%d] (%s)', $idx, json_encode($input)),
            );
        }
    }

    public function testCheckDigit13(): void
    {
        foreach (self::suite()['check_digit_13'] as $idx => $case) {
            $input = self::stringField($case, 'input');
            $expected = self::nullableStringField($case, 'expected');
            self::assertSame(
                $expected,
                Bookland::checkDigit13($input),
                sprintf('check_digit_13[%d] (%s)', $idx, json_encode($input)),
            );
        }
    }

    public function testValid10(): void
    {
        foreach (self::suite()['valid_10'] as $idx => $case) {
            $input = self::stringField($case, 'input');
            $expected = self::boolField($case, 'expected');
            self::assertSame($expected, Bookland::valid10($input), sprintf('valid_10[%d] (%s)', $idx, json_encode($input)));
            self::assertSame($expected, Ranges::default()->valid10($input));
        }
    }

    public function testValid13(): void
    {
        foreach (self::suite()['valid_13'] as $idx => $case) {
            $input = self::stringField($case, 'input');
            $expected = self::boolField($case, 'expected');
            self::assertSame($expected, Bookland::valid13($input), sprintf('valid_13[%d] (%s)', $idx, json_encode($input)));
            self::assertSame($expected, Ranges::default()->valid13($input));
        }
    }

    public function testValid(): void
    {
        foreach (self::suite()['valid'] as $idx => $case) {
            $input = self::stringField($case, 'input');
            $expected = self::boolField($case, 'expected');
            self::assertSame($expected, Bookland::valid($input), sprintf('valid[%d] (%s)', $idx, json_encode($input)));
            self::assertSame($expected, Ranges::default()->valid($input));
        }
    }

    public function testValidCheckDigit(): void
    {
        foreach (self::suite()['valid_check_digit'] as $idx => $case) {
            $input = self::stringField($case, 'input');
            $expected = self::boolField($case, 'expected');
            self::assertSame(
                $expected,
                Bookland::validCheckDigit($input),
                sprintf('valid_check_digit[%d] (%s)', $idx, json_encode($input)),
            );
        }
    }

    public function testParse(): void
    {
        foreach (self::suite()['parse'] as $idx => $case) {
            $input = self::stringField($case, 'input');
            $status = self::stringField($case, 'status');
            $context = sprintf('parse[%d] (%s)', $idx, json_encode($input));

            if ($status === 'valid') {
                $expected = self::stringField($case, 'isbn13');
                self::assertSame($expected, Bookland::parse($input), $context);
                self::assertSame($expected, Ranges::default()->parse($input), $context);
            } elseif ($status === 'not_isbn') {
                try {
                    Bookland::parse($input);
                    self::fail('Expected InvalidIsbnException for ' . $context);
                } catch (InvalidIsbnException) {
                    self::addToAssertionCount(1);
                }
            } elseif ($status === 'unassigned') {
                try {
                    Bookland::parse($input);
                    self::fail('Expected UnassignedIsbnException for ' . $context);
                } catch (UnassignedIsbnException) {
                    self::addToAssertionCount(1);
                }
            } elseif ($status === 'check_digit') {
                try {
                    Bookland::parse($input);
                    self::fail('Expected InvalidCheckDigitException for ' . $context);
                } catch (InvalidCheckDigitException $e) {
                    self::assertSame(self::stringField($case, 'given'), $e->given, $context . ' given');
                    self::assertSame(self::stringField($case, 'corrected'), $e->corrected, $context . ' corrected');
                    self::assertSame(self::stringField($case, 'isbn13'), $e->isbn13, $context . ' isbn13');
                }
            } else {
                self::fail('Unknown parse status: ' . $status);
            }
        }
    }

    public function testTo13(): void
    {
        foreach (self::suite()['to_13'] as $idx => $case) {
            $input = self::stringField($case, 'input');
            $expected = self::nullableStringField($case, 'expected');
            self::assertSame($expected, Bookland::to13($input), sprintf('to_13[%d] (%s)', $idx, json_encode($input)));
            self::assertSame($expected, Ranges::default()->to13($input));
        }
    }

    public function testTo10(): void
    {
        foreach (self::suite()['to_10'] as $idx => $case) {
            $input = self::stringField($case, 'input');
            $expected = self::nullableStringField($case, 'expected');
            self::assertSame($expected, Bookland::to10($input), sprintf('to_10[%d] (%s)', $idx, json_encode($input)));
            self::assertSame($expected, Ranges::default()->to10($input));
        }
    }

    public function testHyphenate(): void
    {
        foreach (self::suite()['hyphenate'] as $idx => $case) {
            $input = self::stringField($case, 'input');
            $expected = self::stringField($case, 'expected');
            self::assertSame(
                $expected,
                Bookland::hyphenate($input),
                sprintf('hyphenate[%d] (%s)', $idx, json_encode($input)),
            );
        }
    }

    public function testDecode(): void
    {
        foreach (self::suite()['decode'] as $idx => $case) {
            $input = self::stringField($case, 'input');
            $context = sprintf('decode[%d] (%s)', $idx, json_encode($input));
            $expected = $case['expected'] ?? null;

            $actual = Bookland::decode($input);
            if ($expected === null) {
                self::assertNull($actual, $context);
                continue;
            }

            self::assertIsArray($expected);
            /** @var array<string, mixed> $expectedMap */
            $expectedMap = $expected;

            self::assertNotNull($actual, $context);
            self::assertSame(self::stringField($expectedMap, 'isbn13'), $actual->isbn13, $context . ' isbn13');
            self::assertSame(self::nullableStringField($expectedMap, 'isbn10'), $actual->isbn10, $context . ' isbn10');
            self::assertSame(self::stringField($expectedMap, 'hyphenated'), $actual->hyphenated, $context . ' hyphenated');
            self::assertSame(self::stringField($expectedMap, 'prefix'), $actual->prefix, $context . ' prefix');
            self::assertSame(self::nullableStringField($expectedMap, 'group'), $actual->group, $context . ' group');
            self::assertSame(
                self::nullableStringField($expectedMap, 'group_name'),
                $actual->groupName,
                $context . ' groupName',
            );
            self::assertSame(
                self::nullableStringField($expectedMap, 'registrant'),
                $actual->registrant,
                $context . ' registrant',
            );
            self::assertSame(
                self::nullableStringField($expectedMap, 'publication'),
                $actual->publication,
                $context . ' publication',
            );
            self::assertSame(
                self::stringField($expectedMap, 'check_digit'),
                $actual->checkDigit,
                $context . ' checkDigit',
            );
            self::assertSame(self::boolField($expectedMap, 'assigned'), $actual->assigned, $context . ' assigned');
            self::assertSame(
                self::nullableStringField($expectedMap, 'language'),
                $actual->language,
                $context . ' language',
            );
            self::assertSame($actual->isbn13, (string) $actual, $context . ' __toString');
        }
    }

    public function testLanguage(): void
    {
        foreach (self::suite()['language'] as $idx => $case) {
            $input = self::stringField($case, 'input');
            $expected = self::nullableStringField($case, 'expected');
            self::assertSame(
                $expected,
                Bookland::language($input),
                sprintf('language[%d] (%s)', $idx, json_encode($input)),
            );
        }
    }

    public function testGroups(): void
    {
        $names = [];
        foreach (Ranges::default()->groups() as $group) {
            $names[$group->prefix . '-' . $group->group] = $group->name;
        }

        foreach (self::suite()['groups'] as $idx => $case) {
            $input = self::stringField($case, 'input');
            $expected = self::nullableStringField($case, 'expected');
            self::assertSame($expected, $names[$input] ?? null, sprintf('groups[%d] (%s)', $idx, $input));
        }
    }

    /**
     * @param array<string, mixed> $map
     */
    private static function stringField(array $map, string $key): string
    {
        $value = $map[$key] ?? null;
        self::assertIsString($value);

        return $value;
    }

    /**
     * @param array<string, mixed> $map
     */
    private static function nullableStringField(array $map, string $key): ?string
    {
        $value = $map[$key] ?? null;
        if ($value === null) {
            return null;
        }
        self::assertIsString($value);

        return $value;
    }

    /**
     * @param array<string, mixed> $map
     */
    private static function boolField(array $map, string $key): bool
    {
        $value = $map[$key] ?? null;
        self::assertIsBool($value);

        return $value;
    }
}
