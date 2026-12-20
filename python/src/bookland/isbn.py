from __future__ import annotations

import re
from dataclasses import dataclass
from typing import TYPE_CHECKING

if TYPE_CHECKING:
    from .ranges import Ranges

_LABEL_RE = re.compile(r"\A[ \t\n\f\r]*isbn(?:-?1[03])?[ \t\n\f\r]*:?", re.IGNORECASE)
_CLEAN_TRANS = str.maketrans(
    {
        "x": "X",
        "-": None,
        " ": None,
        "\t": None,
        "\u00a0": None,
        "\u2010": None,
        "\u2011": None,
        "\u2012": None,
        "\u2013": None,
        "\u2014": None,
        "\u2015": None,
        "\u2212": None,
    }
)

_DIGITS_9_RE = re.compile(r"\A[0-9]{9}\Z")
_DIGITS_12_RE = re.compile(r"\A[0-9]{12}\Z")
_ISBN10_SHAPED_RE = re.compile(r"\A[0-9]{9}[0-9X]\Z")
_ISBN13_SHAPED_RE = re.compile(r"\A97[89][0-9]{10}\Z")

_CHECK_DIGITS_10 = ("0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "X")

_LANGUAGE_PREFIXES: dict[str, str] = {
    "97887": "da",
    "9783": "de",
    "978960": "el",
    "978618": "el",
    "9780": "en",
    "9781": "en",
    "9798": "en",
    "97884": "es",
    "978950": "es",
    "978956": "es",
    "978958": "es",
    "978959": "es",
    "978968": "es",
    "978970": "es",
    "978987": "es",
    "978607": "es",
    "978951": "fi",
    "978952": "fi",
    "9782": "fr",
    "97910": "fr",
    "978963": "hu",
    "978615": "hu",
    "97888": "it",
    "97912": "it",
    "9784": "ja",
    "97889": "ko",
    "97911": "ko",
    "97890": "nl",
    "97894": "nl",
    "97882": "no",
    "97883": "pl",
    "97885": "pt",
    "97865": "pt",
    "978972": "pt",
    "978989": "pt",
    "978973": "ro",
    "978606": "ro",
    "97891": "sv",
    "978975": "tr",
    "978605": "tr",
    "978625": "tr",
    "9787": "zh",
    "978957": "zh",
    "978986": "zh",
}


def _check_digit_10_unchecked(first9: str) -> str:
    total = 0
    for i, ch in enumerate(first9):
        total += (ord(ch) - 48) * (10 - i)
    return _CHECK_DIGITS_10[(11 - (total % 11)) % 11]


def _check_digit_13_unchecked(first12: str) -> str:
    total = 0
    for i, ch in enumerate(first12):
        digit = ord(ch) - 48
        total += digit * 3 if (i & 1) else digit
    return chr(48 + (10 - (total % 10)) % 10)


def _is_isbn10_shaped(cleaned: str) -> bool:
    return _ISBN10_SHAPED_RE.match(cleaned) is not None


def _is_isbn13_shaped(cleaned: str) -> bool:
    return _ISBN13_SHAPED_RE.match(cleaned) is not None


def _resolve_ranges(ranges: Ranges | None) -> Ranges:
    from .ranges import Ranges as RangesCls

    if ranges is None:
        return RangesCls.default()
    if not isinstance(ranges, RangesCls):
        msg = f"ranges must be a Ranges instance, got {type(ranges).__name__}"
        raise TypeError(msg)
    return ranges


def clean(s: str) -> str:
    """Strip leading ISBN label, spaces, and ASCII/Unicode hyphens; normalize x to X."""
    if not isinstance(s, str):
        msg = f"expected str, got {type(s).__name__}"
        raise TypeError(msg)
    return _LABEL_RE.sub("", s, count=1).translate(_CLEAN_TRANS)


def check_digit_10(first9: str) -> str | None:
    """Compute the modulo-11 check character for 9 ASCII digits, or None."""
    if not isinstance(first9, str) or _DIGITS_9_RE.match(first9) is None:
        return None
    return _check_digit_10_unchecked(first9)


def check_digit_13(first12: str) -> str | None:
    """Compute the modulo-10 check digit for 12 ASCII digits, or None."""
    if not isinstance(first12, str) or _DIGITS_12_RE.match(first12) is None:
        return None
    return _check_digit_13_unchecked(first12)


def valid_check_digit(s: str) -> bool:
    """Report whether s cleans to an ISBN-10 or 978/979 ISBN-13 shape with the right check digit.

    Never consults the range table, so it also accepts numbers the International
    ISBN Agency has not assigned, such as 979-0 ISMNs. Use valid for a real ISBN.
    """
    if not isinstance(s, str):
        return False
    cleaned = clean(s)
    if _is_isbn13_shaped(cleaned):
        return _check_digit_13_unchecked(cleaned[:12]) == cleaned[12]
    return (
        _is_isbn10_shaped(cleaned)
        and _check_digit_10_unchecked(cleaned[:9]) == cleaned[9]
    )


def valid_10(s: str, *, ranges: Ranges | None = None) -> bool:
    """Report whether s is a valid ISBN-10: right check digit, in an assigned range."""
    return _resolve_ranges(ranges).valid_10(s)


def valid_13(s: str, *, ranges: Ranges | None = None) -> bool:
    """Report whether s is a valid 978/979 ISBN-13: right check digit, in an assigned range."""
    return _resolve_ranges(ranges).valid_13(s)


def valid(s: str, *, ranges: Ranges | None = None) -> bool:
    """Report whether s is a valid ISBN-10 or ISBN-13: right check digit, in an assigned range."""
    return _resolve_ranges(ranges).valid(s)


def to_13(s: str, *, ranges: Ranges | None = None) -> str | None:
    """Validate s and return its canonical 13-digit ISBN-13, or None."""
    return _resolve_ranges(ranges).to_13(s)


def to_10(s: str, *, ranges: Ranges | None = None) -> str | None:
    """Validate s and return its 10-character ISBN-10 (for 978 prefixes), or None."""
    return _resolve_ranges(ranges).to_10(s)


def language(s: str) -> str | None:
    """Return the ISO 639-1 language code for single-language registration groups, or None."""
    if not isinstance(s, str):
        return None
    cleaned = clean(s)
    if _is_isbn13_shaped(cleaned):
        prefix12 = cleaned[:12]
    elif _is_isbn10_shaped(cleaned):
        prefix12 = f"978{cleaned[:9]}"
    else:
        return None
    return (
        _LANGUAGE_PREFIXES.get(prefix12[:6])
        or _LANGUAGE_PREFIXES.get(prefix12[:5])
        or _LANGUAGE_PREFIXES.get(prefix12[:4])
    )


@dataclass(frozen=True, slots=True)
class ISBN:
    """Immutable decoded ISBN normalized to canonical ISBN-13."""

    isbn13: str
    prefix: str
    group: str | None
    group_name: str | None
    registrant: str | None
    publication: str | None
    check_digit: str

    @classmethod
    def parse(cls, s: str, *, ranges: Ranges | None = None) -> ISBN:
        """Parse and validate s into an immutable ISBN using ranges."""
        return parse(s, ranges=ranges)

    @property
    def assigned(self) -> bool:
        """Report whether both registration group and registrant ranges matched.

        Always True for an ISBN returned by parse or decode, which reject unassigned numbers.
        """
        return (
            self.group is not None
            and self.registrant is not None
            and bool(self.publication)
        )

    @property
    def language(self) -> str | None:
        """Return the inferred ISO 639-1 language code for single-language groups, or None."""
        return language(self.isbn13)

    @property
    def hyphenated(self) -> str:
        """Return the hyphenated ISBN-13 when assigned, or plain isbn13 otherwise."""
        if not self.assigned:
            return self.isbn13
        return f"{self.prefix}-{self.group}-{self.registrant}-{self.publication}-{self.check_digit}"

    def __str__(self) -> str:
        return self.isbn13

    def format(self, hyphenated: bool = False) -> str:
        """Format the ISBN-13, optionally hyphenated when assigned."""
        return self.hyphenated if hyphenated else self.isbn13

    def to_10(self, hyphenated: bool = False) -> str | None:
        """Convert a 978 ISBN to ISBN-10, optionally hyphenated when assigned."""
        if self.prefix != "978":
            return None
        first9 = self.isbn13[3:12]
        cd10 = _check_digit_10_unchecked(first9)
        if not (hyphenated and self.assigned):
            return f"{first9}{cd10}"
        return f"{self.group}-{self.registrant}-{self.publication}-{cd10}"


def parse(s: str, *, ranges: Ranges | None = None) -> ISBN:
    """Parse s into an immutable ISBN.

    Raises InvalidISBNError when s is not shaped like an ISBN, UnassignedISBNError
    when it is outside the assigned ranges, and InvalidCheckDigitError when it is
    inside one with the wrong check digit.
    """
    return _resolve_ranges(ranges).parse(s)


def hyphenate(s: str, *, ranges: Ranges | None = None) -> str:
    """Clean and hyphenate an ISBN-shaped string without checking its check digit."""
    return _resolve_ranges(ranges).hyphenate(s)


def decode(s: str, *, ranges: Ranges | None = None) -> ISBN | None:
    """Validate and decode s into an immutable ISBN, or return None if invalid."""
    return _resolve_ranges(ranges).decode(s)
