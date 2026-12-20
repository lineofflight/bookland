# Changelog

Each package versions independently using SemVer (`MAJOR.MINOR.PATCH`). `MAJOR` marks breaking API changes and `MINOR` backwards-compatible additions in that language package. `PATCH` covers bug fixes and International ISBN Agency range refreshes, which bump every released package automatically and aren't listed here.

## Unreleased

Go, Python, JavaScript, Rust, Elixir, Java, and .NET 2.0.0, PHP 4.0.0, and Ruby 5.0.0.

- Breaking: a valid ISBN must now lie in a range the International ISBN Agency has assigned. `valid`, `valid_10`, and `valid_13` (as each language names them) used to check shape and check digit only, so they accepted numbers that are not ISBNs, such as `979-0` ISMNs for printed music. Validity now depends on the range snapshot.
- Breaking: `parse` reports a number outside the assigned ranges as unassigned, a new error beside not-an-ISBN and bad check digit, whatever its check digit, so a check-digit correction is always a valid ISBN. `to_13`, `to_10`, and `decode` return nothing for such a number.
- Breaking: the decoded value loses `assigned` (`Assigned`, `assigned?`, as each language names it). A decoded ISBN is always assigned, so drop the check.
- Breaking: the group, group name, registrant, and publication of a decoded ISBN are no longer optional or nullable, since a decoded ISBN always has them. Only its ISBN-10 and language can be absent.
- Add `valid_check_digit` for the old meaning of `valid`: shape and check digit, no range lookup. To migrate, call it wherever you relied on that.
- A `Ranges` value validates, parses, and converts against its own table, as it already hyphenated and decoded.
- Go: the module path is now `github.com/lineofflight/bookland/go/v2`.
- PHP skips 2 and 3, which are tags of the old Ruby gem in this repository.

## 2026-12-17

Go, Python, JavaScript, Rust, Elixir, Java, and .NET 1.1.0, PHP 1.2.0, and Ruby 4.1.0.

- List the registration groups in a range snapshot, with their Agency names.

## 2026-12-16

Go, Python, Java, and .NET 1.0.0, JavaScript, Rust, and Elixir 1.0.1, PHP 1.1.0, and Ruby 4.0.0.

- First release of Bookland as one library in nine languages. Ruby is a rewrite of the 3.x gem with a new API.
