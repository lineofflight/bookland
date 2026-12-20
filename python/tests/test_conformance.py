from __future__ import annotations

import json
import unittest
from pathlib import Path

import bookland
from bookland import (
    ISBN,
    InvalidCheckDigitError,
    InvalidISBNError,
    Ranges,
    UnassignedISBNError,
)

SPEC_PATH = Path(__file__).resolve().parents[2] / "spec" / "tests.json"
SUITE = json.loads(SPEC_PATH.read_text(encoding="utf-8"))

EXPECTED_SECTIONS = (
    "clean",
    "check_digit_10",
    "check_digit_13",
    "valid_10",
    "valid_13",
    "valid",
    "valid_check_digit",
    "parse",
    "to_13",
    "to_10",
    "hyphenate",
    "decode",
    "language",
    "groups",
)


class ConformanceTests(unittest.TestCase):
    def test_all_spec_sections_are_covered(self) -> None:
        self.assertEqual(sorted(EXPECTED_SECTIONS), sorted(SUITE.keys()))
        for section in EXPECTED_SECTIONS:
            with self.subTest(section=section):
                self.assertTrue(
                    SUITE[section], f"expected non-empty cases for {section}"
                )

    def test_groups(self) -> None:
        names = {f"{g.prefix}-{g.group}": g.name for g in Ranges.default().groups()}
        for tc in SUITE["groups"]:
            raw = tc["input"]
            with self.subTest(input=raw):
                self.assertEqual(tc["expected"], names.get(raw))

    def test_clean(self) -> None:
        for tc in SUITE["clean"]:
            raw = tc["input"]
            with self.subTest(input=raw):
                self.assertEqual(tc["expected"], bookland.clean(raw))

    def test_check_digit_10(self) -> None:
        for tc in SUITE["check_digit_10"]:
            raw = tc["input"]
            with self.subTest(input=raw):
                self.assertEqual(tc["expected"], bookland.check_digit_10(raw))

    def test_check_digit_13(self) -> None:
        for tc in SUITE["check_digit_13"]:
            raw = tc["input"]
            with self.subTest(input=raw):
                self.assertEqual(tc["expected"], bookland.check_digit_13(raw))

    def test_valid_10(self) -> None:
        for tc in SUITE["valid_10"]:
            raw = tc["input"]
            with self.subTest(input=raw):
                self.assertIs(tc["expected"], bookland.valid_10(raw))
                self.assertIs(tc["expected"], Ranges.default().valid_10(raw))

    def test_valid_13(self) -> None:
        for tc in SUITE["valid_13"]:
            raw = tc["input"]
            with self.subTest(input=raw):
                self.assertIs(tc["expected"], bookland.valid_13(raw))
                self.assertIs(tc["expected"], Ranges.default().valid_13(raw))

    def test_valid(self) -> None:
        for tc in SUITE["valid"]:
            raw = tc["input"]
            with self.subTest(input=raw):
                self.assertIs(tc["expected"], bookland.valid(raw))
                self.assertIs(tc["expected"], Ranges.default().valid(raw))

    def test_valid_check_digit(self) -> None:
        for tc in SUITE["valid_check_digit"]:
            raw = tc["input"]
            with self.subTest(input=raw):
                self.assertIs(tc["expected"], bookland.valid_check_digit(raw))

    def test_parse(self) -> None:
        for tc in SUITE["parse"]:
            raw = tc["input"]
            status = tc["status"]
            with self.subTest(input=raw, status=status):
                if status == "valid":
                    for parsed in (
                        bookland.parse(raw),
                        ISBN.parse(raw),
                        Ranges.default().parse(raw),
                    ):
                        self.assertIsInstance(parsed, ISBN)
                        self.assertEqual(tc["isbn13"], parsed.isbn13)
                        self.assertEqual(tc["isbn13"], str(parsed))
                        self.assertEqual(tc["isbn13"], parsed.format())
                elif status == "not_isbn":
                    with self.assertRaises(InvalidISBNError):
                        bookland.parse(raw)
                    with self.assertRaises(InvalidISBNError):
                        ISBN.parse(raw)
                elif status == "unassigned":
                    for fn in (bookland.parse, ISBN.parse, Ranges.default().parse):
                        with self.assertRaises(UnassignedISBNError):
                            fn(raw)
                elif status == "check_digit":
                    with self.assertRaises(InvalidCheckDigitError) as ctx:
                        bookland.parse(raw)
                    self.assertEqual(tc["given"], ctx.exception.given)
                    self.assertEqual(tc["corrected"], ctx.exception.corrected)
                    self.assertEqual(tc["isbn13"], ctx.exception.isbn13)
                else:
                    self.fail(f"unknown parse status {status!r}")

    def test_to_13(self) -> None:
        for tc in SUITE["to_13"]:
            raw = tc["input"]
            expected = tc["expected"]
            with self.subTest(input=raw):
                self.assertEqual(expected, bookland.to_13(raw))
                self.assertEqual(expected, Ranges.default().to_13(raw))
                if expected is None:
                    self.assertIsNone(bookland.decode(raw))
                else:
                    self.assertEqual(expected, str(bookland.parse(raw)))

    def test_to_10(self) -> None:
        for tc in SUITE["to_10"]:
            raw = tc["input"]
            expected = tc["expected"]
            with self.subTest(input=raw):
                self.assertEqual(expected, bookland.to_10(raw))
                self.assertEqual(expected, Ranges.default().to_10(raw))
                decoded = bookland.decode(raw)
                if expected is None:
                    self.assertIsNone(None if decoded is None else decoded.to_10())
                else:
                    self.assertIsNotNone(decoded)
                    assert decoded is not None
                    self.assertEqual(expected, decoded.to_10())
                    self.assertEqual(expected, bookland.parse(raw).to_10())

    def test_hyphenate(self) -> None:
        for tc in SUITE["hyphenate"]:
            raw = tc["input"]
            expected = tc["expected"]
            with self.subTest(input=raw):
                self.assertEqual(expected, bookland.hyphenate(raw))
                self.assertEqual(expected, Ranges.default().hyphenate(raw))

    def test_decode(self) -> None:
        for tc in SUITE["decode"]:
            raw = tc["input"]
            expected = tc["expected"]
            with self.subTest(input=raw):
                decoded = bookland.decode(raw)
                self.assertEqual(decoded, Ranges.default().decode(raw))
                if expected is None:
                    self.assertIsNone(decoded)
                    with self.assertRaises(bookland.BooklandError):
                        bookland.parse(raw)
                else:
                    self.assertIsNotNone(decoded)
                    assert decoded is not None
                    self.assertEqual(decoded, bookland.parse(raw))
                    self.assertEqual(expected["isbn13"], decoded.isbn13)
                    self.assertEqual(expected["isbn13"], str(decoded))
                    self.assertEqual(expected["isbn10"], decoded.to_10())
                    self.assertEqual(expected["hyphenated"], decoded.hyphenated)
                    self.assertEqual(
                        expected["hyphenated"], decoded.format(hyphenated=True)
                    )
                    self.assertEqual(expected["prefix"], decoded.prefix)
                    self.assertEqual(expected["group"], decoded.group)
                    self.assertEqual(expected["group_name"], decoded.group_name)
                    self.assertEqual(expected["registrant"], decoded.registrant)
                    self.assertEqual(expected["publication"], decoded.publication)
                    self.assertEqual(expected["check_digit"], decoded.check_digit)
                    self.assertIs(expected["assigned"], decoded.assigned)
                    self.assertEqual(expected["language"], decoded.language)

    def test_language(self) -> None:
        for tc in SUITE["language"]:
            raw = tc["input"]
            with self.subTest(input=raw):
                self.assertEqual(tc["expected"], bookland.language(raw))


if __name__ == "__main__":
    unittest.main()
