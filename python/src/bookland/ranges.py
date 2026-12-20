from __future__ import annotations

import json
import threading
from dataclasses import dataclass
from importlib import resources
from pathlib import Path
from types import MappingProxyType
from typing import TYPE_CHECKING, Any, NoReturn

from .errors import (
    BooklandError,
    InvalidCheckDigitError,
    InvalidISBNError,
    UnassignedISBNError,
)
from .isbn import (
    ISBN,
    _check_digit_10_unchecked,
    _check_digit_13_unchecked,
    _is_isbn10_shaped,
    _is_isbn13_shaped,
    clean,
)

if TYPE_CHECKING:
    import os
    from collections.abc import Mapping

_POWERS_OF_10: tuple[int, ...] = (
    1,
    10,
    100,
    1_000,
    10_000,
    100_000,
    1_000_000,
    10_000_000,
)


@dataclass(frozen=True, slots=True)
class _Rule:
    low: int
    high: int
    length: int


@dataclass(frozen=True, slots=True)
class _GroupEntry:
    name: str
    ranges: tuple[_Rule, ...]


@dataclass(frozen=True, slots=True)
class Group:
    """A registration group in a range snapshot, such as 979, 8 and United States."""

    prefix: str
    group: str
    name: str


_default_ranges: Ranges | None = None
_default_lock = threading.Lock()


def _parse_string_field(data: dict[str, Any], field: str) -> str:
    val = data.get(field)
    if val is None:
        return ""
    if type(val) is not str:
        msg = f"{field} must be a string"
        raise ValueError(msg)
    return val


def _parse_rules(raw_rules: object, context: str) -> tuple[_Rule, ...]:
    if type(raw_rules) is not list:
        msg = f"ranges for {context} must be a list"
        raise ValueError(msg)
    parsed: list[_Rule] = []
    for triple in raw_rules:
        if (
            type(triple) is not list
            or len(triple) != 3
            or not all(type(item) is int for item in triple)
        ):
            msg = f"invalid rule {triple!r} in {context}"
            raise ValueError(msg)
        low, high, length = int(triple[0]), int(triple[1]), int(triple[2])
        if low < 0 or high < low or high > 9_999_999 or length < 1 or length > 7:
            msg = f"out-of-bounds rule {triple!r} in {context}"
            raise ValueError(msg)
        parsed.append(_Rule(low=low, high=high, length=length))
    return tuple(parsed)


def _match_part(rules: tuple[_Rule, ...] | None, digits: str) -> str | None:
    if not rules or not digits:
        return None
    seven = digits[:7]
    val = int(seven, 10) * _POWERS_OF_10[7 - len(seven)]
    for rule in rules:
        if rule.low <= val <= rule.high:
            if rule.length > len(digits):
                return None
            return digits[: rule.length]
    return None


class Ranges:
    """Immutable snapshot of the International ISBN Agency range table."""

    __slots__ = ("_date", "_groups", "_hash", "_prefixes", "_serial", "_source")

    _source: str
    _serial: str
    _date: str
    _prefixes: Mapping[str, tuple[_Rule, ...]]
    _groups: Mapping[str, _GroupEntry]
    _hash: int

    def __init__(self) -> None:
        msg = "use Ranges.default(), Ranges.from_json(), or Ranges.from_file()"
        raise TypeError(msg)

    @classmethod
    def _create(
        cls,
        *,
        source: str,
        serial: str,
        date: str,
        prefixes: dict[str, tuple[_Rule, ...]],
        groups: dict[str, _GroupEntry],
    ) -> Ranges:
        instance = object.__new__(cls)
        frozen_prefixes = MappingProxyType(dict(prefixes))
        frozen_groups = MappingProxyType(dict(groups))
        computed_hash = hash(
            (
                source,
                serial,
                date,
                tuple(sorted(frozen_prefixes.items())),
                tuple(sorted(frozen_groups.items())),
            )
        )
        object.__setattr__(instance, "_source", source)
        object.__setattr__(instance, "_serial", serial)
        object.__setattr__(instance, "_date", date)
        object.__setattr__(instance, "_prefixes", frozen_prefixes)
        object.__setattr__(instance, "_groups", frozen_groups)
        object.__setattr__(instance, "_hash", computed_hash)
        return instance

    @classmethod
    def default(cls) -> Ranges:
        """Return the lazily loaded, thread-safe embedded International ISBN Agency range table."""
        global _default_ranges
        if _default_ranges is None:
            with _default_lock:
                if _default_ranges is None:
                    raw = (
                        resources.files("bookland")
                        .joinpath("data")
                        .joinpath("ranges.json")
                        .read_bytes()
                    )
                    _default_ranges = cls.from_json(raw)
        return _default_ranges

    @classmethod
    def from_json(cls, payload: str | bytes) -> Ranges:
        """Parse a ranges.json string or UTF-8 bytes into an immutable Ranges instance."""
        if isinstance(payload, bytes):
            text = payload.decode("utf-8")
        elif isinstance(payload, str):
            text = payload
        else:
            msg = f"expected str or bytes, got {type(payload).__name__}"
            raise TypeError(msg)

        data = json.loads(text)
        if type(data) is not dict:
            msg = "ranges JSON root must be an object"
            raise ValueError(msg)

        raw_prefixes = data.get("prefixes")
        raw_groups = data.get("groups")
        if (
            type(raw_prefixes) is not dict
            or not raw_prefixes
            or type(raw_groups) is not dict
            or not raw_groups
        ):
            msg = "ranges JSON must contain non-empty prefixes and groups objects"
            raise ValueError(msg)

        source = _parse_string_field(data, "source")
        serial = _parse_string_field(data, "serial")
        date = _parse_string_field(data, "date")

        prefixes: dict[str, tuple[_Rule, ...]] = {}
        for key, rules in raw_prefixes.items():
            if type(key) is not str or not key:
                msg = "prefix key must be a non-empty string"
                raise ValueError(msg)
            prefixes[key] = _parse_rules(rules, key)

        groups: dict[str, _GroupEntry] = {}
        for key, entry in raw_groups.items():
            if type(key) is not str or not key:
                msg = "group key must be a non-empty string"
                raise ValueError(msg)
            if type(entry) is not dict:
                msg = f"group {key} must be an object"
                raise ValueError(msg)
            name = entry.get("name")
            if type(name) is not str:
                msg = f"group {key} name must be a string"
                raise ValueError(msg)
            raw_rules = entry.get("ranges")
            rule_list = [] if raw_rules is None else raw_rules
            groups[key] = _GroupEntry(name=name, ranges=_parse_rules(rule_list, key))

        return cls._create(
            source=source,
            serial=serial,
            date=date,
            prefixes=prefixes,
            groups=groups,
        )

    @classmethod
    def from_file(cls, path: str | os.PathLike[str]) -> Ranges:
        """Read a ranges.json file from path into an immutable Ranges instance."""
        return cls.from_json(Path(path).read_bytes())

    @property
    def source(self) -> str:
        return self._source

    @property
    def serial(self) -> str:
        return self._serial

    @property
    def date(self) -> str:
        return self._date

    def groups(self) -> tuple[Group, ...]:
        """Return the registration groups, sorted by prefix and then by group as strings."""
        groups: list[Group] = []
        for key in sorted(self._groups):
            prefix, _, group = key.partition("-")
            groups.append(
                Group(prefix=prefix, group=group, name=self._groups[key].name)
            )
        return tuple(groups)

    def hyphenate(self, s: str) -> str:
        """Clean s and hyphenate ISBN-10 or ISBN-13 strings against this range table."""
        cleaned = clean(s)
        if _is_isbn13_shaped(cleaned):
            prefix12 = cleaned[:12]
        elif _is_isbn10_shaped(cleaned):
            prefix12 = f"978{cleaned[:9]}"
        else:
            return cleaned

        prefix, group, _group_name, registrant, publication = self._split_parts(
            prefix12
        )
        if publication is None:
            return cleaned
        if len(cleaned) == 10:
            return f"{group}-{registrant}-{publication}-{cleaned[9]}"
        return f"{prefix}-{group}-{registrant}-{publication}-{cleaned[12]}"

    def valid_10(self, s: str) -> bool:
        """Report whether s is a valid ISBN-10: right check digit, in a range this table assigns."""
        if not isinstance(s, str):
            return False
        cleaned = clean(s)
        return (
            _is_isbn10_shaped(cleaned)
            and _check_digit_10_unchecked(cleaned[:9]) == cleaned[9]
            and self._assigned(f"978{cleaned[:9]}")
        )

    def valid_13(self, s: str) -> bool:
        """Report whether s is a valid 978/979 ISBN-13: right check digit, in a range this table assigns."""
        if not isinstance(s, str):
            return False
        cleaned = clean(s)
        return (
            _is_isbn13_shaped(cleaned)
            and _check_digit_13_unchecked(cleaned[:12]) == cleaned[12]
            and self._assigned(cleaned[:12])
        )

    def valid(self, s: str) -> bool:
        """Report whether s is a valid ISBN-10 or ISBN-13: right check digit, in a range this table assigns."""
        return self.decode(s) is not None

    def parse(self, s: str) -> ISBN:
        """Parse s into an immutable ISBN against this range table.

        Raises InvalidISBNError when s is not shaped like an ISBN, UnassignedISBNError
        when it is outside the ranges this table assigns, and InvalidCheckDigitError
        when it is inside one with the wrong check digit, so a correction is always an ISBN.
        """
        cleaned = clean(s) if isinstance(s, str) else ""
        if _is_isbn13_shaped(cleaned):
            prefix12 = cleaned[:12]
        elif _is_isbn10_shaped(cleaned):
            prefix12 = f"978{cleaned[:9]}"
        else:
            msg = f"invalid ISBN: {s!r}"
            raise InvalidISBNError(msg)

        prefix, group, group_name, registrant, publication = self._split_parts(prefix12)
        if publication is None:
            msg = f"unassigned ISBN: {s!r}"
            raise UnassignedISBNError(msg)

        isbn13 = f"{prefix12}{_check_digit_13_unchecked(prefix12)}"
        if len(cleaned) == 10:
            corrected = f"{cleaned[:9]}{_check_digit_10_unchecked(cleaned[:9])}"
        else:
            corrected = isbn13
        if cleaned != corrected:
            raise InvalidCheckDigitError(
                given=cleaned,
                corrected=corrected,
                isbn13=isbn13,
            )
        return ISBN(
            isbn13=isbn13,
            prefix=prefix,
            group=group,
            group_name=group_name,
            registrant=registrant,
            publication=publication,
            check_digit=isbn13[12],
        )

    def to_13(self, s: str) -> str | None:
        """Validate s against this range table and return its 13-digit ISBN-13, or None."""
        isbn = self.decode(s)
        return None if isbn is None else isbn.isbn13

    def to_10(self, s: str) -> str | None:
        """Validate s against this range table and return its ISBN-10 (for 978 prefixes), or None."""
        isbn = self.decode(s)
        return None if isbn is None else isbn.to_10()

    def decode(self, s: str) -> ISBN | None:
        """Validate s and decode its segments against this range table, or return None."""
        try:
            return self.parse(s)
        except BooklandError:
            return None

    def _assigned(self, prefix12: str) -> bool:
        return self._split_parts(prefix12)[4] is not None

    def _split_parts(
        self,
        prefix12: str,
    ) -> tuple[str, str | None, str | None, str | None, str | None]:
        prefix = prefix12[:3]
        group = _match_part(self._prefixes.get(prefix), prefix12[3:12])
        if group is None or len(group) >= 9:
            return (prefix, None, None, None, None)

        group_entry = self._groups.get(f"{prefix}-{group}")
        if group_entry is None:
            return (prefix, None, None, None, None)

        rest = prefix12[3 + len(group) : 12]
        registrant = _match_part(group_entry.ranges, rest)
        if registrant is None or len(registrant) >= len(rest):
            return (prefix, group, group_entry.name, None, None)

        publication = rest[len(registrant) :]
        return (prefix, group, group_entry.name, registrant, publication)

    def __setattr__(self, name: str, value: object) -> NoReturn:
        msg = "Ranges is immutable"
        raise AttributeError(msg)

    def __delattr__(self, name: str) -> NoReturn:
        msg = "Ranges is immutable"
        raise AttributeError(msg)

    def __eq__(self, other: object) -> bool:
        if not isinstance(other, Ranges):
            return NotImplemented
        return (
            self._hash == other._hash
            and self._source == other._source
            and self._serial == other._serial
            and self._date == other._date
            and self._prefixes == other._prefixes
            and self._groups == other._groups
        )

    def __hash__(self) -> int:
        return self._hash

    def __repr__(self) -> str:
        return f"Ranges(serial={self._serial!r}, date={self._date!r}, groups={len(self._groups)})"
