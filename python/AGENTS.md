# Bookland Python Package

- Target: Python >= 3.10, zero runtime dependencies, full type annotations (`py.typed`), immutable value types.
- Version: `bookland.__version__` and `pyproject.toml` use plain SemVer (`1.0.0`), with patch bumps for range updates.
- Embedded ranges: `src/bookland/data/ranges.json` (loaded via `importlib.resources`) must match root `../../ranges.json` byte for byte.
- API: top-level `clean`, `check_digit_10`, `check_digit_13`, `valid_10`, `valid_13`, `valid`, `parse`, `to_13`, `to_10`, `hyphenate`, `decode`, `language`; immutable `ISBN` and `Group` dataclasses and `Ranges` (`default`, `from_json`, `from_file`, `groups`, `hyphenate`, `decode`); `BooklandError`, `InvalidISBNError`, `InvalidCheckDigitError`.
- Test: `PYTHONPATH=src python3 -m unittest discover -s tests -v`.
- Lint and typecheck: `ruff check src tests`, `ruff format --check src tests`, and `mypy src tests`.
