//! Zero-dependency, immutable, offline ISBN-10 and ISBN-13 toolkit.
//!
//! `bookland` provides pure ISBN cleaning, check-digit calculation, validation,
//! parsing, ISBN-10/ISBN-13 conversion, International ISBN Agency range-based
//! hyphenation, structural decoding, and registration-group language inference.
//!
//! An embedded snapshot of the International ISBN Agency range table powers
//! [`Ranges::default`], [`hyphenate`], and [`decode`] completely offline.
//! Callers can parse a newer `ranges.json` snapshot via [`Ranges::from_json`]
//! or [`Ranges::from_file`] without mutating global state.
//!
//! For live book metadata and library catalogue lookups, see <https://isbn.io>.
//!
//! # Examples
//!
//! ```
//! use bookland::{decode, hyphenate, parse, ParseError};
//!
//! assert_eq!(parse("0-8044-2957-x"), Ok("9780804429573".to_string()));
//! assert_eq!(hyphenate("0141439513"), "0-14-143951-3");
//!
//! let info = decode("ISBN 978-0-14-143951-8").unwrap();
//! assert_eq!(info.group_name.as_deref(), Some("English language"));
//! assert_eq!(info.language, Some("en"));
//!
//! assert_eq!(
//!     parse("0-8044-2957-3"),
//!     Err(ParseError::CheckDigit {
//!         given: "0804429573".to_string(),
//!         corrected: "080442957X".to_string(),
//!         isbn13: "9780804429573".to_string(),
//!     })
//! );
//! ```

#![forbid(unsafe_code)]

mod isbn;
mod json;
mod ranges;

pub use isbn::{
    check_digit_10, check_digit_13, clean, language, parse, to_10, to_13, valid, valid_10,
    valid_13, ParseError,
};
pub use ranges::{decode, hyphenate, Decoded, Ranges, RangesError};
