from __future__ import annotations

import json
import os
import pickle
import subprocess
import sys
import tempfile
import threading
import unittest
from dataclasses import FrozenInstanceError, fields, is_dataclass, replace
from importlib import resources
from pathlib import Path
from typing import Any, cast

import bookland
from bookland import (
    ISBN,
    BooklandError,
    Group,
    InvalidCheckDigitError,
    InvalidISBNError,
    Ranges,
    UnassignedISBNError,
)

PYTHON_ROOT = Path(__file__).resolve().parents[1]
REPO_ROOT = PYTHON_ROOT.parent
ROOT_RANGES_PATH = REPO_ROOT / "ranges.json"
EMBEDDED_RANGES_PATH = PYTHON_ROOT / "src" / "bookland" / "data" / "ranges.json"
PY_TYPED_PATH = PYTHON_ROOT / "src" / "bookland" / "py.typed"
PYPROJECT_PATH = PYTHON_ROOT / "pyproject.toml"

CUSTOM_RANGES_JSON = """\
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
"""


class BooklandPackageTests(unittest.TestCase):
    def test_version_and_packaging_metadata(self) -> None:
        self.assertRegex(bookland.__version__, r"\A2\.\d+\.\d+\Z")
        self.assertTrue(PY_TYPED_PATH.is_file())
        self.assertTrue(PYPROJECT_PATH.is_file())

        if sys.version_info >= (3, 11):
            import tomllib

            manifest = tomllib.loads(PYPROJECT_PATH.read_text(encoding="utf-8"))
            project = manifest["project"]
            self.assertEqual("bookland", project["name"])
            self.assertEqual(bookland.__version__, project["version"])
            self.assertEqual("MIT", project["license"])
            self.assertEqual(">=3.10", project["requires-python"])
            self.assertEqual([], project["dependencies"])
            self.assertTrue(manifest["tool"]["mypy"]["strict"])
            self.assertEqual("py310", manifest["tool"]["ruff"]["target-version"])

    def test_embedded_ranges_matches_root_byte_for_byte(self) -> None:
        root_bytes = ROOT_RANGES_PATH.read_bytes()
        embedded_bytes = EMBEDDED_RANGES_PATH.read_bytes()
        resource_bytes = (
            resources.files("bookland")
            .joinpath("data")
            .joinpath("ranges.json")
            .read_bytes()
        )
        self.assertGreater(len(embedded_bytes), 0)
        self.assertEqual(
            root_bytes,
            embedded_bytes,
            "python/src/bookland/data/ranges.json is out of sync with root ranges.json",
        )
        self.assertEqual(root_bytes, resource_bytes)

    def test_isbn_dataclass_immutability_and_slots(self) -> None:
        self.assertTrue(is_dataclass(ISBN))
        self.assertEqual(
            (
                "isbn13",
                "prefix",
                "group",
                "group_name",
                "registrant",
                "publication",
                "check_digit",
            ),
            tuple(f.name for f in fields(ISBN)),
        )

        a = bookland.parse("978-0-14-143951-8")
        b = bookland.parse("0141439513")
        self.assertEqual(a, b)
        self.assertEqual(hash(a), hash(b))
        self.assertEqual("found", {a: "found"}[b])
        self.assertFalse(hasattr(a, "__dict__"))

        a_any = cast("Any", a)
        with self.assertRaises(FrozenInstanceError):
            a_any.isbn13 = "9780000000002"
        with self.assertRaises((FrozenInstanceError, TypeError, AttributeError)):
            a_any.extra = "nope"

        self.assertFalse(hasattr(a, "assigned"))
        for name in ("group", "group_name", "registrant", "publication"):
            self.assertEqual("str", ISBN.__annotations__[name])

        hand_built = replace(a, registrant="1414", publication="3951")
        self.assertEqual("978-0-1414-3951-8", hand_built.hyphenated)
        self.assertEqual("0-1414-3951-3", hand_built.to_10(hyphenated=True))

    def test_isbn_formatting_and_to_10(self) -> None:
        isbn = bookland.parse("0-8044-2957-x")
        self.assertEqual("9780804429573", str(isbn))
        self.assertEqual("9780804429573", isbn.format())
        self.assertEqual("9780804429573", isbn.format(False))
        self.assertEqual("978-0-8044-2957-3", isbn.hyphenated)
        self.assertEqual("978-0-8044-2957-3", isbn.format(True))
        self.assertEqual("978-0-8044-2957-3", isbn.format(hyphenated=True))
        self.assertEqual("080442957X", isbn.to_10())
        self.assertEqual("080442957X", isbn.to_10(False))
        self.assertEqual("0-8044-2957-X", isbn.to_10(True))
        self.assertEqual("0-8044-2957-X", isbn.to_10(hyphenated=True))

        isbn_979 = bookland.parse("979-10-375-0000-7")
        self.assertEqual("9791037500007", str(isbn_979))
        self.assertEqual("979-10-375-0000-7", isbn_979.hyphenated)
        self.assertIsNone(isbn_979.to_10())
        self.assertIsNone(isbn_979.to_10(hyphenated=True))

        # Unassigned registrant, then unassigned group.
        for unassigned in ("9786270000001", "9786990000008"):
            with self.subTest(unassigned=unassigned):
                with self.assertRaises(UnassignedISBNError):
                    bookland.parse(unassigned)
                self.assertIsNone(bookland.decode(unassigned))

    def test_error_hierarchy_attributes_and_pickling(self) -> None:
        self.assertTrue(issubclass(BooklandError, ValueError))
        self.assertTrue(issubclass(InvalidISBNError, BooklandError))
        self.assertTrue(issubclass(InvalidCheckDigitError, BooklandError))
        self.assertTrue(issubclass(UnassignedISBNError, BooklandError))
        self.assertFalse(issubclass(UnassignedISBNError, InvalidISBNError))
        self.assertFalse(issubclass(InvalidISBNError, UnassignedISBNError))

        with self.assertRaises(UnassignedISBNError) as unassigned_ctx:
            bookland.parse("979-0-0065-0001-7")
        unassigned_err = unassigned_ctx.exception
        self.assertIn("979-0-0065-0001-7", str(unassigned_err))
        restored_unassigned = pickle.loads(pickle.dumps(unassigned_err))
        self.assertIsInstance(restored_unassigned, UnassignedISBNError)
        self.assertEqual(str(unassigned_err), str(restored_unassigned))

        with self.assertRaises(InvalidCheckDigitError) as ctx:
            bookland.parse("0-8044-2957-3")
        err = ctx.exception
        self.assertIsInstance(err, ValueError)
        self.assertIsInstance(err, BooklandError)
        self.assertEqual("0804429573", err.given)
        self.assertEqual("080442957X", err.corrected)
        self.assertEqual("9780804429573", err.isbn13)
        self.assertIn("0804429573", str(err))
        self.assertIn("080442957X", str(err))

        restored = pickle.loads(pickle.dumps(err))
        self.assertIsInstance(restored, InvalidCheckDigitError)
        self.assertEqual(err.given, restored.given)
        self.assertEqual(err.corrected, restored.corrected)
        self.assertEqual(err.isbn13, restored.isbn13)
        self.assertEqual(str(err), str(restored))

        with self.assertRaises(AttributeError):
            cast("Any", err).given = "mutated"

    def test_ranges_default_is_lazy_singleton_and_immutable(self) -> None:
        src_dir = str(PYTHON_ROOT / "src")
        script = (
            "import bookland\n"
            "import bookland.ranges as rmod\n"
            "assert rmod._default_ranges is None, 'loaded eagerly'\n"
            "assert bookland.valid_check_digit('9780141439518')\n"
            "assert rmod._default_ranges is None\n"
            "assert bookland.check_digit_13('978014143951') == '8'\n"
            "assert rmod._default_ranges is None\n"
            "assert bookland.language('9780141439518') == 'en'\n"
            "assert rmod._default_ranges is None\n"
            "assert bookland.valid('9780141439518')\n"
            "assert rmod._default_ranges is not None, 'valid ignored ranges'\n"
            "r1 = bookland.Ranges.default()\n"
            "r2 = bookland.Ranges.default()\n"
            "assert r1 is r2, 'not singleton'\n"
            "print('ok', end='')\n"
        )
        env = os.environ.copy()
        env["PYTHONPATH"] = src_dir
        proc = subprocess.run(
            [sys.executable, "-c", script],
            env=env,
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(0, proc.returncode, proc.stderr)
        self.assertEqual("ok", proc.stdout)

        default = Ranges.default()
        self.assertTrue(default.serial)
        self.assertTrue(default.date)
        self.assertTrue(default.source)
        self._assert_ranges_immutable(default)

    def test_groups(self) -> None:
        self.assertEqual(
            (
                Group(prefix="978", group="0", name="Custom English"),
                Group(prefix="978", group="699", name="Custom Group"),
            ),
            Ranges.from_json(CUSTOM_RANGES_JSON).groups(),
        )
        keys = [f"{g.prefix}-{g.group}" for g in Ranges.default().groups()]
        self.assertEqual(sorted(keys), keys)

    def test_custom_ranges_from_json_bytes_and_file_do_not_mutate_default(self) -> None:
        default_before = Ranges.default()
        default_serial = default_before.serial

        custom_str = Ranges.from_json(CUSTOM_RANGES_JSON)
        custom_bytes = Ranges.from_json(CUSTOM_RANGES_JSON.encode("utf-8"))
        self.assertEqual(custom_str, custom_bytes)
        self.assertEqual(hash(custom_str), hash(custom_bytes))
        self._assert_ranges_immutable(custom_str)

        self.assertEqual("custom-serial-1", custom_str.serial)
        self.assertEqual("Wed, 16 Dec 2026 12:00:00 UTC", custom_str.date)
        self.assertEqual("https://example.test/ranges.xml", custom_str.source)

        self.assertEqual("978-0-1414-3951-8", custom_str.hyphenate("9780141439518"))
        self.assertEqual(
            "0-1414-3951-3", bookland.hyphenate("0141439513", ranges=custom_str)
        )

        parsed_custom = bookland.parse("9786990000008", ranges=custom_str)
        self.assertEqual("699", parsed_custom.group)
        self.assertEqual("Custom Group", parsed_custom.group_name)
        self.assertEqual("00", parsed_custom.registrant)
        self.assertEqual("0000", parsed_custom.publication)
        self.assertEqual("978-699-00-0000-8", parsed_custom.hyphenated)
        self.assertEqual("699-00-0000-7", parsed_custom.to_10(hyphenated=True))
        self.assertEqual(parsed_custom, custom_str.decode("9786990000008"))
        self.assertEqual(
            parsed_custom, bookland.decode("9786990000008", ranges=custom_str)
        )

        with tempfile.TemporaryDirectory() as tmpdir:
            path = Path(tmpdir) / "custom_ranges.json"
            path.write_text(CUSTOM_RANGES_JSON, encoding="utf-8")
            from_path = Ranges.from_file(path)
            from_str_path = Ranges.from_file(str(path))
            self.assertEqual(custom_str, from_path)
            self.assertEqual(custom_str, from_str_path)
            self._assert_ranges_immutable(from_path)

        self.assertIs(default_before, Ranges.default())
        self.assertEqual(default_serial, Ranges.default().serial)
        self.assertEqual("978-0-14-143951-8", bookland.hyphenate("9780141439518"))
        with self.assertRaises(UnassignedISBNError):
            bookland.parse("9786990000008")

    def test_validity_follows_ranges(self) -> None:
        custom = Ranges.from_json(CUSTOM_RANGES_JSON)

        # 978-3 is assigned in Ranges.default() but absent from the custom ranges.
        german13, german10 = "9783161484100", "316148410X"
        self.assertTrue(bookland.valid(german13))
        self.assertTrue(bookland.valid_13(german13))
        self.assertTrue(bookland.valid_10(german10))
        self.assertEqual(german13, bookland.to_13(german10))
        self.assertEqual(german10, bookland.to_10(german13))
        self.assertEqual("978-3-16-148410-0", bookland.parse(german13).hyphenated)

        for given in (german13, german10):
            with self.subTest(given=given):
                self.assertTrue(bookland.valid_check_digit(given))
                self.assertFalse(custom.valid(given))
                self.assertFalse(bookland.valid(given, ranges=custom))
                self.assertIsNone(custom.to_13(given))
                self.assertIsNone(bookland.to_13(given, ranges=custom))
                self.assertIsNone(custom.to_10(given))
                self.assertIsNone(bookland.to_10(given, ranges=custom))
                self.assertIsNone(custom.decode(given))
                self.assertIsNone(bookland.decode(given, ranges=custom))
                with self.assertRaises(UnassignedISBNError):
                    custom.parse(given)
                with self.assertRaises(UnassignedISBNError):
                    bookland.parse(given, ranges=custom)
                with self.assertRaises(UnassignedISBNError):
                    ISBN.parse(given, ranges=custom)
        self.assertFalse(custom.valid_13(german13))
        self.assertFalse(bookland.valid_13(german13, ranges=custom))
        self.assertFalse(custom.valid_10(german10))
        self.assertFalse(bookland.valid_10(german10, ranges=custom))

        # 978-0 is assigned in both.
        english13, english10 = "9780141439518", "0141439513"
        for ranges in (custom, Ranges.default()):
            with self.subTest(serial=ranges.serial):
                self.assertTrue(ranges.valid(english13))
                self.assertTrue(ranges.valid(english10))
                self.assertTrue(ranges.valid_13(english13))
                self.assertFalse(ranges.valid_13(english10))
                self.assertTrue(ranges.valid_10(english10))
                self.assertFalse(ranges.valid_10(english13))
                self.assertEqual(english13, ranges.to_13(english10))
                self.assertEqual(english10, ranges.to_10(english13))
                parsed = ranges.parse(english10)
                self.assertEqual(english13, parsed.isbn13)
                self.assertEqual(parsed, ranges.decode(english13))
                with self.assertRaises(InvalidCheckDigitError) as ctx:
                    ranges.parse("9780141439510")
                self.assertEqual(english13, ctx.exception.corrected)
        self.assertTrue(bookland.valid(english13, ranges=custom))
        self.assertEqual("1414", custom.parse(english13).registrant)

        # A wrong check digit outside the ranges is unassigned: no correction makes it an ISBN.
        for given in ("9790006500018", german13[:12] + "9", "3161484100"):
            with self.subTest(given=given):
                self.assertFalse(bookland.valid_check_digit(given))
                with self.assertRaises(UnassignedISBNError):
                    custom.parse(given)
        with self.assertRaises(UnassignedISBNError):
            bookland.parse("9790006500018")
        with self.assertRaises(InvalidCheckDigitError):
            bookland.parse("3161484100")

    def test_invalid_inputs_and_malformed_ranges(self) -> None:
        bad_str = cast("Any", None)
        bad_ranges = cast("Any", "bad")

        self.assertFalse(bookland.valid(bad_str))
        self.assertFalse(bookland.valid_10(bad_str))
        self.assertFalse(bookland.valid_13(bad_str))
        self.assertFalse(bookland.valid_check_digit(bad_str))
        self.assertFalse(Ranges.default().valid(bad_str))
        self.assertFalse(Ranges.default().valid_10(bad_str))
        self.assertFalse(Ranges.default().valid_13(bad_str))
        self.assertIsNone(Ranges.default().to_13(bad_str))
        self.assertIsNone(Ranges.default().to_10(bad_str))
        self.assertIsNone(bookland.check_digit_10(bad_str))
        self.assertIsNone(bookland.check_digit_13(bad_str))
        self.assertIsNone(bookland.to_13(bad_str))
        self.assertIsNone(bookland.to_10(bad_str))
        self.assertIsNone(bookland.language(bad_str))
        self.assertIsNone(bookland.decode(bad_str))
        self.assertIsNone(Ranges.default().decode(bad_str))

        with self.assertRaises(InvalidISBNError):
            bookland.parse(bad_str)
        with self.assertRaises(InvalidISBNError):
            Ranges.default().parse(bad_str)
        with self.assertRaises(TypeError):
            bookland.clean(bad_str)
        with self.assertRaises(TypeError):
            bookland.hyphenate(bad_str)
        with self.assertRaises(TypeError):
            bookland.parse("9780141439518", ranges=bad_ranges)
        with self.assertRaises(TypeError):
            bookland.hyphenate("9780141439518", ranges=bad_ranges)
        with self.assertRaises(TypeError):
            bookland.decode("9780141439518", ranges=bad_ranges)
        for fn in (
            bookland.valid,
            bookland.valid_10,
            bookland.valid_13,
            bookland.to_13,
            bookland.to_10,
        ):
            with self.subTest(fn=fn.__name__), self.assertRaises(TypeError):
                fn("9780141439518", ranges=bad_ranges)
        with self.assertRaises(TypeError):
            Ranges()

        with self.assertRaises(TypeError):
            Ranges.from_json(bad_str)
        with self.assertRaises(json.JSONDecodeError):
            Ranges.from_json("")
        with self.assertRaises(json.JSONDecodeError):
            Ranges.from_json("{not json")
        with self.assertRaises(UnicodeDecodeError):
            Ranges.from_json(b"\xff\xfe")

        ok_group = '{"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}'
        bad_payloads = [
            "[]",
            "{}",
            f'{{"prefixes": {{}}, "groups": {ok_group}}}',
            '{"prefixes": {"978": [[0,5999999,1]]}, "groups": {}}',
            f'{{"prefixes": {{"978": [[0,5999999]]}}, "groups": {ok_group}}}',
            f'{{"prefixes": {{"978": [[0,5999999,1,2]]}}, "groups": {ok_group}}}',
            f'{{"prefixes": {{"978": [[true,5999999,1]]}}, "groups": {ok_group}}}',
            f'{{"prefixes": {{"978": [[-1,5999999,1]]}}, "groups": {ok_group}}}',
            f'{{"prefixes": {{"978": [[6000000,5999999,1]]}}, "groups": {ok_group}}}',
            f'{{"prefixes": {{"978": [[0,10000000,1]]}}, "groups": {ok_group}}}',
            f'{{"prefixes": {{"978": [[0,5999999,0]]}}, "groups": {ok_group}}}',
            f'{{"prefixes": {{"978": [[0,5999999,8]]}}, "groups": {ok_group}}}',
        ]
        for bad_json in bad_payloads:
            with self.subTest(bad_json=bad_json), self.assertRaises(ValueError):
                Ranges.from_json(bad_json)

    def test_thread_safe_concurrent_operations(self) -> None:
        custom = Ranges.from_json(CUSTOM_RANGES_JSON)
        errors: list[Exception] = []

        def worker() -> None:
            try:
                for _ in range(25):
                    self.assertEqual(
                        "978-0-14-143951-8", bookland.hyphenate("9780141439518")
                    )
                    self.assertEqual(
                        "978-0-1414-3951-8", custom.hyphenate("9780141439518")
                    )
                    self.assertEqual(
                        "080442957X", bookland.parse("0-8044-2957-x").to_10()
                    )
                    self.assertEqual(
                        "1414",
                        bookland.parse("9780141439518", ranges=custom).registrant,
                    )
            except (AssertionError, BooklandError) as exc:  # pragma: no cover
                errors.append(exc)

        threads = [threading.Thread(target=worker) for _ in range(8)]
        for t in threads:
            t.start()
        for t in threads:
            t.join()
        self.assertEqual([], errors)

    def _assert_ranges_immutable(self, ranges: Ranges) -> None:
        self.assertFalse(hasattr(ranges, "__dict__"))
        ranges_any = cast("Any", ranges)
        with self.assertRaises(AttributeError):
            ranges_any.serial = "mutated"
        with self.assertRaises(AttributeError):
            ranges_any.new_attr = "mutated"
        prefixes_any = cast("Any", ranges._prefixes)
        groups_any = cast("Any", ranges._groups)
        with self.assertRaises(TypeError):
            prefixes_any["978"] = ()
        with self.assertRaises(TypeError):
            groups_any["978-0"] = None


if __name__ == "__main__":
    unittest.main()
