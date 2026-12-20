<?php

declare(strict_types=1);

namespace LineOfFlight\Bookland\Tests;

use Error;
use LineOfFlight\Bookland\Bookland;
use LineOfFlight\Bookland\Group;
use LineOfFlight\Bookland\BooklandException;
use LineOfFlight\Bookland\InvalidCheckDigitException;
use LineOfFlight\Bookland\InvalidIsbnException;
use LineOfFlight\Bookland\Isbn;
use LineOfFlight\Bookland\Ranges;
use LineOfFlight\Bookland\UnassignedIsbnException;
use PHPUnit\Framework\TestCase;
use ReflectionClass;
use RuntimeException;

final class BooklandTest extends TestCase
{
    private const CUSTOM_RANGES_JSON = <<<'JSON'
        {
          "source": "https://example.test/ranges.xml",
          "serial": "custom-serial-1",
          "date": "Wed, 16 Dec 2026 12:00:00 UTC",
          "prefixes": {
            "978": [[0, 999999, 1], [6990000, 6999999, 3]]
          },
          "groups": {
            "978-0": {"name": "Custom English", "ranges": [[0, 9999999, 4]]},
            "978-699": {"name": "Custom Group", "ranges": [[0, 9999999, 2]]}
          }
        }
        JSON;

    public function testReadonlyClassesAndImmutability(): void
    {
        $isbnReflection = new ReflectionClass(Isbn::class);
        self::assertTrue($isbnReflection->isReadOnly());
        self::assertTrue($isbnReflection->isFinal());

        $rangesReflection = new ReflectionClass(Ranges::class);
        self::assertTrue($rangesReflection->isReadOnly());
        self::assertTrue($rangesReflection->isFinal());

        $booklandReflection = new ReflectionClass(Bookland::class);
        self::assertTrue($booklandReflection->isReadOnly());
        self::assertTrue($booklandReflection->isFinal());

        $isbn = Isbn::parse('ISBN 978-0-14-143951-8');
        self::assertSame('9780141439518', (string) $isbn);

        $this->expectException(Error::class);
        /** @phpstan-ignore property.readOnlyAssignOutOfClass */
        $isbn->isbn13 = '0000000000000';
    }

    public function testIsbnValueObjectFormattingAndEquality(): void
    {
        $a = Isbn::parse('978-0-14-143951-8');
        $b = Isbn::parse('0141439513');
        self::assertEquals($a, $b);
        self::assertSame('9780141439518', $a->format());
        self::assertSame('978-0-14-143951-8', $a->format(hyphenated: true));
        self::assertSame('0141439513', $a->to10());
        self::assertSame('0-14-143951-3', $a->to10(hyphenated: true));

        $isbnX = Isbn::parse('0-8044-2957-x');
        self::assertSame('9780804429573', (string) $isbnX);
        self::assertSame('978-0-8044-2957-3', $isbnX->format(hyphenated: true));
        self::assertSame('080442957X', $isbnX->to10());
        self::assertSame('0-8044-2957-X', $isbnX->to10(hyphenated: true));

        $isbn979 = Isbn::parse('979-10-375-0000-7');
        self::assertSame('9791037500007', $isbn979->format());
        self::assertSame('979-10-375-0000-7', $isbn979->format(hyphenated: true));
        self::assertNull($isbn979->to10());
        self::assertNull($isbn979->to10(hyphenated: true));

        // A hand-built value with no publication element falls back to the plain ISBN-10.
        $handBuilt = new Isbn(
            isbn13: '9786270000001',
            isbn10: '6270000009',
            hyphenated: '9786270000001',
            prefix: '978',
            group: '627',
            groupName: 'Pakistan',
            registrant: null,
            publication: null,
            checkDigit: '1',
            language: null,
        );
        self::assertSame('6270000009', $handBuilt->to10(hyphenated: true));

        $this->expectException(UnassignedIsbnException::class);
        Isbn::parse('9786270000001');
    }

    public function testExceptionHierarchyAndReadonlyFields(): void
    {
        self::assertTrue((new ReflectionClass(BooklandException::class))->isSubclassOf(RuntimeException::class));
        self::assertTrue((new ReflectionClass(InvalidIsbnException::class))->isSubclassOf(BooklandException::class));
        self::assertTrue((new ReflectionClass(InvalidCheckDigitException::class))->isSubclassOf(BooklandException::class));
        self::assertSame(BooklandException::class, get_parent_class(UnassignedIsbnException::class));

        try {
            Bookland::parse('invalid');
            self::fail('Expected InvalidIsbnException');
        } catch (BooklandException $e) {
            self::assertInstanceOf(InvalidIsbnException::class, $e);
        }

        try {
            Bookland::parse('979-0-0065-0001-7');
            self::fail('Expected UnassignedIsbnException');
        } catch (BooklandException $e) {
            self::assertInstanceOf(UnassignedIsbnException::class, $e);
            self::assertStringContainsString('979-0-0065-0001-7', $e->getMessage());
        }

        try {
            Bookland::parse('0-8044-2957-3');
            self::fail('Expected InvalidCheckDigitException');
        } catch (InvalidCheckDigitException $e) {
            self::assertSame('0804429573', $e->given);
            self::assertSame('080442957X', $e->corrected);
            self::assertSame('9780804429573', $e->isbn13);
            self::assertStringContainsString('0804429573', $e->getMessage());
            self::assertStringContainsString('080442957X', $e->getMessage());

            $this->expectException(Error::class);
            /** @phpstan-ignore property.readOnlyAssignOutOfClass */
            $e->given = '0000000000';
        }
    }

    public function testDefaultRangesMetadataAndCaching(): void
    {
        $r1 = Ranges::default();
        $r2 = Ranges::default();

        self::assertSame($r1, $r2);
        self::assertNotSame('', $r1->source());
        self::assertNotSame('', $r1->serial());
        self::assertNotSame('', $r1->date());
    }

    public function testGroupsAreListedInOrder(): void
    {
        self::assertEquals(
            [new Group('978', '0', 'Custom English'), new Group('978', '699', 'Custom Group')],
            Ranges::fromJson(self::CUSTOM_RANGES_JSON)->groups(),
        );

        $keys = array_map(
            static fn(Group $group): string => $group->prefix . '-' . $group->group,
            Ranges::default()->groups(),
        );
        $sorted = $keys;
        sort($sorted, SORT_STRING);
        self::assertSame($sorted, $keys);
    }

    public function testCustomRangesFromJsonAndFromFileDoNotMutateDefault(): void
    {
        $defaultBefore = Ranges::default();
        $defaultSerial = $defaultBefore->serial();

        $custom = Ranges::fromJson(self::CUSTOM_RANGES_JSON);
        self::assertSame('https://example.test/ranges.xml', $custom->source());
        self::assertSame('custom-serial-1', $custom->serial());
        self::assertSame('Wed, 16 Dec 2026 12:00:00 UTC', $custom->date());

        self::assertSame('978-0-1414-3951-8', $custom->hyphenate('9780141439518'));
        self::assertSame('0-1414-3951-3', Bookland::hyphenate('0141439513', $custom));

        $decodedCustom = Bookland::decode('9786990000008', $custom);
        self::assertNotNull($decodedCustom);
        self::assertSame('699', $decodedCustom->group);
        self::assertSame('Custom Group', $decodedCustom->groupName);
        self::assertSame('00', $decodedCustom->registrant);
        self::assertSame('0000', $decodedCustom->publication);
        self::assertSame('978-699-00-0000-8', $decodedCustom->hyphenated);
        self::assertSame('699-00-0000-7', $decodedCustom->to10(hyphenated: true));
        self::assertEquals($decodedCustom, $custom->decode('9786990000008'));
        self::assertEquals($decodedCustom, Isbn::parse('9786990000008', $custom));

        $tmpFile = tempnam(sys_get_temp_dir(), 'bookland_ranges_');
        self::assertIsString($tmpFile);
        try {
            file_put_contents($tmpFile, self::CUSTOM_RANGES_JSON);
            $fromFile = Ranges::fromFile($tmpFile);
            self::assertEquals($custom, $fromFile);
        } finally {
            @unlink($tmpFile);
        }

        self::assertSame($defaultBefore, Ranges::default());
        self::assertSame($defaultSerial, Ranges::default()->serial());
        self::assertSame('978-0-14-143951-8', Bookland::hyphenate('9780141439518'));

        self::assertNull(Bookland::decode('9786990000008'));
    }

    public function testValidityFollowsRanges(): void
    {
        $custom = Ranges::fromJson(self::CUSTOM_RANGES_JSON);

        // 978-3 is assigned in the default ranges but absent from the custom ones.
        $german13 = '9783161484100';
        $german10 = '316148410X';
        self::assertTrue(Bookland::valid($german13));
        self::assertTrue(Bookland::valid13($german13));
        self::assertTrue(Bookland::valid10($german10));
        self::assertTrue(Bookland::validCheckDigit($german13));
        self::assertTrue(Bookland::validCheckDigit($german10));

        self::assertFalse($custom->valid($german13));
        self::assertFalse($custom->valid($german10));
        self::assertFalse($custom->valid13($german13));
        self::assertFalse($custom->valid10($german10));
        self::assertFalse(Bookland::valid($german13, $custom));
        self::assertFalse(Bookland::valid13($german13, $custom));
        self::assertFalse(Bookland::valid10($german10, $custom));
        self::assertNull($custom->to13($german10));
        self::assertNull($custom->to10($german13));
        self::assertNull($custom->decode($german13));
        self::assertNull(Bookland::to13($german10, $custom));
        self::assertNull(Bookland::to10($german13, $custom));
        self::assertNull(Bookland::decode($german13, $custom));

        foreach ([
            static fn(): string => $custom->parse($german13),
            static fn(): string => Bookland::parse($german13, $custom),
            static fn(): Isbn => Isbn::parse($german13, $custom),
            // A wrong check digit outside the ranges is unassigned: no correction makes it an ISBN.
            static fn(): string => Bookland::parse('9790006500018'),
        ] as $parse) {
            try {
                $parse();
                self::fail('Expected UnassignedIsbnException');
            } catch (UnassignedIsbnException) {
                self::addToAssertionCount(1);
            }
        }

        // 978-0 is assigned in both.
        self::assertSame('9780141439518', $custom->parse('0141439513'));
        self::assertSame('9780141439518', Bookland::parse('0141439513', $custom));
        self::assertTrue($custom->valid('9780141439518'));
        self::assertTrue($custom->valid13('9780141439518'));
        self::assertTrue($custom->valid10('0141439513'));
        self::assertFalse($custom->valid10('9780141439518'));
        self::assertFalse($custom->valid13('0141439513'));
        self::assertSame('9780141439518', $custom->to13('0141439513'));
        self::assertSame('0141439513', $custom->to10('9780141439518'));
        self::assertSame('0141439513', Bookland::to10('9780141439518', $custom));

        try {
            $custom->parse('9780141439510');
            self::fail('Expected InvalidCheckDigitException');
        } catch (InvalidCheckDigitException $e) {
            self::assertSame('9780141439518', $e->corrected);
        }
    }

    public function testMalformedRangesPayloadsAndUnreadableFilesAreRejected(): void
    {
        $invalidPayloads = [
            '',
            '{not json',
            '[]',
            '{}',
            '{"prefixes": [], "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}',
            '{"prefixes": {}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}',
            '{"prefixes": {"978": [[0,5999999,1]]}, "groups": {}}',
            '{"prefixes": {"978": [[0,5999999]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}',
            '{"prefixes": {"978": [[0,5999999,1,2]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}',
            '{"prefixes": {"978": [[-1,5999999,1]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}',
            '{"prefixes": {"978": [[6000000,5999999,1]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}',
            '{"prefixes": {"978": [[0,10000000,1]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}',
            '{"prefixes": {"978": [[0,5999999,0]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}',
            '{"prefixes": {"978": [[0,5999999,8]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}',
            '{"prefixes": {"978": [[0,5999999,1.5]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}',
            '{"source": 123, "prefixes": {"978": [[0,5999999,1]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}',
            '{"prefixes": {"978": [[0,5999999,1]]}, "groups": {"978-0": {"name": 42, "ranges": [[0,1999999,2]]}}}',
        ];

        foreach ($invalidPayloads as $payload) {
            try {
                Ranges::fromJson($payload);
                self::fail('Expected BooklandException for payload: ' . $payload);
            } catch (BooklandException) {
                self::addToAssertionCount(1);
            }
        }

        foreach (['', '/nonexistent/path/ranges.json', 'https://example.test/ranges.json'] as $badPath) {
            try {
                Ranges::fromFile($badPath);
                self::fail('Expected BooklandException for path: ' . $badPath);
            } catch (BooklandException) {
                self::addToAssertionCount(1);
            }
        }
    }
}
