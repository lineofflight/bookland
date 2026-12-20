# Bookland Rust Crate

- Target: Rust >= 1.70 (edition 2021), zero dependencies (`[dependencies]` and `[dev-dependencies]` empty), `#![forbid(unsafe_code)]`, immutable types.
- Version: `2.0.0` in `Cargo.toml` and `Cargo.lock` using plain SemVer, with patch bumps for range updates.
- Embedded ranges: `ranges.json` (embedded via `include_str!("../ranges.json")`) must match root `../ranges.json` byte for byte.
- API: top-level `clean`, `check_digit_10`, `check_digit_13`, `valid_check_digit`, `valid_10`, `valid_13`, `valid`, `parse`, `to_13`, `to_10`, `hyphenate`, `decode`, `language`, plus `Ranges` (`default`, `from_json`, `from_file`, `source`, `serial`, `date`, `groups`, `valid_10`, `valid_13`, `valid`, `parse`, `to_13`, `to_10`, `hyphenate`, `decode`), `Decoded`, `Group`, `ParseError` (`NotIsbn`, `Unassigned`, `CheckDigit`), and `RangesError`.
- Validity: `valid`, `valid_10`, `valid_13`, `parse`, `to_13`, `to_10`, and `decode` require an assigned range, checked before the check digit. The top-level functions delegate to `Ranges::default()`. Only `valid_check_digit` ignores ranges.
- Commands: `cargo test`, `cargo clippy --all-targets -- -D warnings`, `cargo fmt --check`, and `cargo package --allow-dirty --list`.
