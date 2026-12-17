# Bookland Rust Crate

- Target: Rust >= 1.70 (edition 2021), zero dependencies (`[dependencies]` and `[dev-dependencies]` empty), `#![forbid(unsafe_code)]`, immutable types.
- Version: `1.0.0` in `Cargo.toml` using plain SemVer, with patch bumps for range updates.
- Embedded ranges: `ranges.json` (embedded via `include_str!("../ranges.json")`) must match root `../ranges.json` byte for byte.
- API: top-level `clean`, `check_digit_10`, `check_digit_13`, `valid_10`, `valid_13`, `valid`, `parse`, `to_13`, `to_10`, `hyphenate`, `decode`, `language`, plus `Ranges` (`default`, `from_json`, `from_file`, `source`, `serial`, `date`, `groups`, `hyphenate`, `decode`), `Decoded`, `Group`, `ParseError`, and `RangesError`.
- Commands: `cargo test`, `cargo clippy --all-targets -- -D warnings`, `cargo fmt --check`, and `cargo package --allow-dirty --list`.
