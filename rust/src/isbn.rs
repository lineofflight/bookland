use std::error::Error;
use std::fmt;

/// Error returned by [`parse`] when an input is not a valid ISBN.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum ParseError {
    /// Input is not shaped like an ISBN-10 or a `978`/`979` ISBN-13.
    NotIsbn,
    /// Input has valid ISBN-10 or `978`/`979` ISBN-13 shape, but its final
    /// character does not match the expected check digit.
    CheckDigit {
        /// Cleaned input as given.
        given: String,
        /// Input in its original 10- or 13-character form with the right check digit.
        corrected: String,
        /// Canonical 13-digit ISBN-13 with the right check digit.
        isbn13: String,
    },
}

impl fmt::Display for ParseError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::NotIsbn => f.write_str("not an ISBN"),
            Self::CheckDigit {
                given, corrected, ..
            } => match corrected.chars().next_back() {
                Some(expected) => write!(f, "bad check digit: {given} should end in {expected}"),
                None => f.write_str("bad check digit"),
            },
        }
    }
}

impl Error for ParseError {}

/// Strips a leading `ISBN` / `ISBN-10` / `ISBN-13` label, removes ASCII and
/// Unicode hyphens, dashes, spaces, tabs, and no-break spaces, and normalizes
/// lowercase `'x'` to `'X'`.
///
/// All other characters, including newlines, are left untouched.
pub fn clean(input: &str) -> String {
    let rest = strip_leading_label(input);
    let mut out = String::with_capacity(rest.len());
    for ch in rest.chars() {
        match ch {
            '-' | ' ' | '\t' | '\u{00A0}' | '\u{2010}'..='\u{2015}' | '\u{2212}' => {}
            'x' => out.push('X'),
            _ => out.push(ch),
        }
    }
    out
}

/// Strips `(?i)\A\s*isbn(?:-?1[03])?\s*:?` where `\s` is ASCII whitespace.
fn strip_leading_label(input: &str) -> &str {
    let bytes = input.as_bytes();
    let mut pos = 0;
    while pos < bytes.len() && bytes[pos].is_ascii_whitespace() {
        pos += 1;
    }
    if pos + 4 > bytes.len() || !bytes[pos..pos + 4].eq_ignore_ascii_case(b"isbn") {
        return input;
    }
    pos += 4;

    if pos + 3 <= bytes.len()
        && bytes[pos] == b'-'
        && bytes[pos + 1] == b'1'
        && (bytes[pos + 2] == b'0' || bytes[pos + 2] == b'3')
    {
        pos += 3;
    } else if pos + 2 <= bytes.len()
        && bytes[pos] == b'1'
        && (bytes[pos + 1] == b'0' || bytes[pos + 1] == b'3')
    {
        pos += 2;
    }

    while pos < bytes.len() && bytes[pos].is_ascii_whitespace() {
        pos += 1;
    }
    if pos < bytes.len() && bytes[pos] == b':' {
        pos += 1;
    }

    &input[pos..]
}

/// Computes the modulo-11 ISBN-10 check character (`'0'..='9'` or `'X'`) for
/// exactly 9 ASCII digits.
///
/// Returns `None` for any other input without cleaning.
pub fn check_digit_10(first9: &str) -> Option<char> {
    if first9.len() != 9 || !is_ascii_digits(first9.as_bytes()) {
        return None;
    }
    Some(check_digit_10_unchecked(first9.as_bytes()))
}

pub(crate) fn check_digit_10_unchecked(first9: &[u8]) -> char {
    debug_assert_eq!(first9.len(), 9);
    let mut sum: u32 = 0;
    for (i, &b) in first9.iter().enumerate() {
        sum += u32::from(b - b'0') * (10 - i as u32);
    }
    let check = (11 - (sum % 11)) % 11;
    if check == 10 {
        'X'
    } else {
        char::from(b'0' + check as u8)
    }
}

/// Computes the modulo-10 (weights 1 and 3) ISBN-13 check digit (`'0'..='9'`)
/// for exactly 12 ASCII digits.
///
/// Returns `None` for any other input without cleaning.
pub fn check_digit_13(first12: &str) -> Option<char> {
    if first12.len() != 12 || !is_ascii_digits(first12.as_bytes()) {
        return None;
    }
    Some(check_digit_13_unchecked(first12.as_bytes()))
}

pub(crate) fn check_digit_13_unchecked(first12: &[u8]) -> char {
    debug_assert_eq!(first12.len(), 12);
    let mut sum: u32 = 0;
    for (i, &b) in first12.iter().enumerate() {
        let d = u32::from(b - b'0');
        sum += if i % 2 == 1 { d * 3 } else { d };
    }
    char::from(b'0' + ((10 - (sum % 10)) % 10) as u8)
}

/// Cleans `input` and reports whether it is a valid ISBN-10.
pub fn valid_10(input: &str) -> bool {
    let c = clean(input);
    let bytes = c.as_bytes();
    is_isbn10_shaped(bytes) && check_digit_10_unchecked(&bytes[..9]) == char::from(bytes[9])
}

/// Cleans `input` and reports whether it is a valid `978` or `979` ISBN-13.
pub fn valid_13(input: &str) -> bool {
    let c = clean(input);
    let bytes = c.as_bytes();
    is_isbn13_shaped(bytes) && check_digit_13_unchecked(&bytes[..12]) == char::from(bytes[12])
}

/// Cleans `input` and reports whether it is a valid ISBN-10 or ISBN-13.
pub fn valid(input: &str) -> bool {
    let c = clean(input);
    let bytes = c.as_bytes();
    if is_isbn13_shaped(bytes) {
        check_digit_13_unchecked(&bytes[..12]) == char::from(bytes[12])
    } else if is_isbn10_shaped(bytes) {
        check_digit_10_unchecked(&bytes[..9]) == char::from(bytes[9])
    } else {
        false
    }
}

/// Cleans `input` and returns its canonical 13-digit ISBN-13.
///
/// Returns [`ParseError::CheckDigit`] when `input` has valid ISBN-10 or
/// `978`/`979` ISBN-13 shape with the wrong check digit, and
/// [`ParseError::NotIsbn`] otherwise.
pub fn parse(input: &str) -> Result<String, ParseError> {
    let c = clean(input);
    let bytes = c.as_bytes();
    if is_isbn13_shaped(bytes) {
        let want = check_digit_13_unchecked(&bytes[..12]);
        if char::from(bytes[12]) != want {
            let mut fixed = String::with_capacity(13);
            fixed.push_str(&c[..12]);
            fixed.push(want);
            return Err(ParseError::CheckDigit {
                given: c,
                corrected: fixed.clone(),
                isbn13: fixed,
            });
        }
        Ok(c)
    } else if is_isbn10_shaped(bytes) {
        let want10 = check_digit_10_unchecked(&bytes[..9]);
        let mut isbn13 = String::with_capacity(13);
        isbn13.push_str("978");
        isbn13.push_str(&c[..9]);
        let cd13 = check_digit_13_unchecked(isbn13.as_bytes());
        isbn13.push(cd13);

        if char::from(bytes[9]) != want10 {
            let mut corrected = String::with_capacity(10);
            corrected.push_str(&c[..9]);
            corrected.push(want10);
            return Err(ParseError::CheckDigit {
                given: c,
                corrected,
                isbn13,
            });
        }
        Ok(isbn13)
    } else {
        Err(ParseError::NotIsbn)
    }
}

/// Cleans and validates `input`, converting a valid ISBN-10 to its `978`
/// ISBN-13 and returning a valid ISBN-13 as 13 digits.
///
/// Returns `None` for invalid shapes or bad check digits.
pub fn to_13(input: &str) -> Option<String> {
    parse(input).ok()
}

/// Cleans and validates `input`, converting a valid `978` ISBN-13 to its
/// 10-character ISBN-10 and returning a valid ISBN-10 as 10 characters.
///
/// Returns `None` for `979` ISBNs, invalid shapes, or bad check digits.
pub fn to_10(input: &str) -> Option<String> {
    let c = clean(input);
    let bytes = c.as_bytes();
    if is_isbn10_shaped(bytes) && check_digit_10_unchecked(&bytes[..9]) == char::from(bytes[9]) {
        Some(c)
    } else if is_isbn13_shaped(bytes)
        && bytes.starts_with(b"978")
        && check_digit_13_unchecked(&bytes[..12]) == char::from(bytes[12])
    {
        let mut out = String::with_capacity(10);
        out.push_str(&c[3..12]);
        out.push(check_digit_10_unchecked(&bytes[3..12]));
        Some(out)
    } else {
        None
    }
}

/// Cleans `input` and returns the two-letter ISO 639-1 language code for
/// single-language ISBN registration groups.
///
/// Returns `None` when `input` is not ISBN-shaped or belongs to a multilingual
/// or unassigned registration group. Does not verify the check digit.
pub fn language(input: &str) -> Option<&'static str> {
    let c = clean(input);
    let bytes = c.as_bytes();
    let mut buf = [0u8; 6];
    if is_isbn13_shaped(bytes) {
        buf.copy_from_slice(&bytes[..6]);
    } else if is_isbn10_shaped(bytes) {
        buf[..3].copy_from_slice(b"978");
        buf[3..6].copy_from_slice(&bytes[..3]);
    } else {
        return None;
    }

    language_for_prefix(&buf[..6])
        .or_else(|| language_for_prefix(&buf[..5]))
        .or_else(|| language_for_prefix(&buf[..4]))
}

fn language_for_prefix(prefix: &[u8]) -> Option<&'static str> {
    match prefix {
        b"97887" => Some("da"),
        b"9783" => Some("de"),
        b"978960" | b"978618" => Some("el"),
        b"9780" | b"9781" | b"9798" => Some("en"),
        b"97884" | b"978950" | b"978956" | b"978958" | b"978959" | b"978968" | b"978970"
        | b"978987" | b"978607" => Some("es"),
        b"978951" | b"978952" => Some("fi"),
        b"9782" | b"97910" => Some("fr"),
        b"978963" | b"978615" => Some("hu"),
        b"97888" | b"97912" => Some("it"),
        b"9784" => Some("ja"),
        b"97889" | b"97911" => Some("ko"),
        b"97890" | b"97894" => Some("nl"),
        b"97882" => Some("no"),
        b"97883" => Some("pl"),
        b"97885" | b"97865" | b"978972" | b"978989" => Some("pt"),
        b"978973" | b"978606" => Some("ro"),
        b"97891" => Some("sv"),
        b"978975" | b"978605" | b"978625" => Some("tr"),
        b"9787" | b"978957" | b"978986" => Some("zh"),
        _ => None,
    }
}

pub(crate) fn is_isbn13_shaped(bytes: &[u8]) -> bool {
    bytes.len() == 13
        && (bytes.starts_with(b"978") || bytes.starts_with(b"979"))
        && is_ascii_digits(bytes)
}

pub(crate) fn is_isbn10_shaped(bytes: &[u8]) -> bool {
    bytes.len() == 10
        && is_ascii_digits(&bytes[..9])
        && (bytes[9].is_ascii_digit() || bytes[9] == b'X')
}

fn is_ascii_digits(bytes: &[u8]) -> bool {
    !bytes.is_empty() && bytes.iter().all(u8::is_ascii_digit)
}
