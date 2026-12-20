from __future__ import annotations

from typing import TYPE_CHECKING

if TYPE_CHECKING:
    from collections.abc import Callable


class BooklandError(ValueError):
    """Base error raised by bookland parsing operations."""


class InvalidISBNError(BooklandError):
    """Raised when an input is not shaped like an ISBN-10 or 978/979 ISBN-13."""


class UnassignedISBNError(BooklandError):
    """Raised when an ISBN-shaped input is outside the assigned ranges, such as a 979-0 ISMN."""


def _restore_invalid_check_digit_error(
    message: str,
    given: str,
    corrected: str,
    isbn13: str,
) -> InvalidCheckDigitError:
    return InvalidCheckDigitError(
        message,
        given=given,
        corrected=corrected,
        isbn13=isbn13,
    )


class InvalidCheckDigitError(BooklandError):
    """Raised when an input in an assigned range has the wrong check digit."""

    __slots__ = ("_corrected", "_given", "_isbn13")

    _given: str
    _corrected: str
    _isbn13: str

    def __init__(
        self,
        message: str | None = None,
        *,
        given: str,
        corrected: str,
        isbn13: str,
    ) -> None:
        self._given = str(given)
        self._corrected = str(corrected)
        self._isbn13 = str(isbn13)
        super().__init__(
            message
            or f"invalid check digit for {self._given} (expected {self._corrected})"
        )

    @property
    def given(self) -> str:
        return self._given

    @property
    def corrected(self) -> str:
        return self._corrected

    @property
    def isbn13(self) -> str:
        return self._isbn13

    def __reduce__(
        self,
    ) -> tuple[
        Callable[[str, str, str, str], InvalidCheckDigitError],
        tuple[str, str, str, str],
    ]:
        return (
            _restore_invalid_check_digit_error,
            (str(self), self._given, self._corrected, self._isbn13),
        )
