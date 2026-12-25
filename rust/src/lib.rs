//! Validate, convert, and hyphenate ISBNs offline, using the official ISBN ranges.
//!
//! `bookland` provides pure ISBN cleaning, check-digit calculation, validation,
//! parsing, ISBN-10/ISBN-13 conversion, International ISBN Agency range-based
//! hyphenation, structural decoding, and registration-group language inference.
//!
//! An embedded snapshot of the International ISBN Agency range table powers
//! [`Ranges::default`] and the top-level functions completely offline. Callers
//! can parse a newer `ranges.json` snapshot via [`Ranges::from_json`] or
//! [`Ranges::from_file`] without mutating global state.
//!
//! A number is valid only when it has the right check digit and falls in a
//! range the International ISBN Agency has assigned. Unassigned numbers, such
//! as `979-0` ISMNs for printed music, are not ISBNs. Validity therefore
//! depends on the range snapshot: a number in a newly assigned range is invalid
//! until you update the crate or load a fresher `ranges.json`.
//! [`valid_check_digit`] checks shape and check digit alone.
//!
//! For live book metadata and library catalogue lookups, see <https://isbn.io>.
//!
//! # Examples
//!
//! ```
//! use bookland::{decode, hyphenate, parse, valid, valid_check_digit, ParseError};
//!
//! assert_eq!(parse("0-8044-2957-x"), Ok("9780804429573".to_string()));
//! assert_eq!(hyphenate("0141439513"), "0-14-143951-3");
//!
//! let info = decode("ISBN 978-0-14-143951-8").unwrap();
//! assert_eq!(info.group_name, "English language");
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
//!
//! // A 979-0 ISMN has a right check digit but is not an ISBN.
//! assert!(valid_check_digit("9790006500017"));
//! assert!(!valid("9790006500017"));
//! assert_eq!(parse("9790006500017"), Err(ParseError::Unassigned));
//! ```

#![forbid(unsafe_code)]

mod isbn;
mod json;
mod ranges;

pub use isbn::{check_digit_10, check_digit_13, clean, language, valid_check_digit, ParseError};
pub use ranges::{
    decode, hyphenate, parse, to_10, to_13, valid, valid_10, valid_13, Decoded, Group, Ranges,
    RangesError,
};
