use std::collections::BTreeMap;
use std::error::Error;
use std::fmt;
use std::fs;
use std::io;
use std::path::Path;
use std::sync::OnceLock;

use crate::isbn::{
    check_digit_10_unchecked, clean, is_isbn10_shaped, is_isbn13_shaped, language, parse,
};
use crate::json::parse_ranges_json;

const EMBEDDED_RANGES_JSON: &str = include_str!("../ranges.json");

static DEFAULT_RANGES: OnceLock<Ranges> = OnceLock::new();

/// Error returned when loading or parsing a `ranges.json` payload fails.
#[derive(Debug)]
pub struct RangesError {
    kind: RangesErrorKind,
}

#[derive(Debug)]
enum RangesErrorKind {
    Io(io::Error),
    Parse(String),
}

impl RangesError {
    pub(crate) fn parse(message: impl Into<String>) -> Self {
        Self {
            kind: RangesErrorKind::Parse(message.into()),
        }
    }

    fn io(err: io::Error) -> Self {
        Self {
            kind: RangesErrorKind::Io(err),
        }
    }
}

impl fmt::Display for RangesError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match &self.kind {
            RangesErrorKind::Io(err) => write!(f, "failed to read ranges file: {err}"),
            RangesErrorKind::Parse(msg) => write!(f, "invalid ranges JSON: {msg}"),
        }
    }
}

impl Error for RangesError {
    fn source(&self) -> Option<&(dyn Error + 'static)> {
        match &self.kind {
            RangesErrorKind::Io(err) => Some(err),
            RangesErrorKind::Parse(_) => None,
        }
    }
}

/// Structural segments and metadata decoded from a valid ISBN.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Decoded {
    /// Canonical 13-digit ISBN-13.
    pub isbn13: String,
    /// Equivalent 10-character ISBN-10 for `978` prefixes, or `None` for `979`.
    pub isbn10: Option<String>,
    /// Hyphenated ISBN-13 when assigned, or plain `isbn13` when unassigned.
    pub hyphenated: String,
    /// GS1 prefix (`"978"` or `"979"`).
    pub prefix: String,
    /// Registration group digits (such as `"0"` or `"627"`), or `None` when unassigned.
    pub group: Option<String>,
    /// International ISBN Agency name for the registration group, or `None` when unassigned.
    pub group_name: Option<String>,
    /// Registrant element digits, or `None` when unassigned.
    pub registrant: Option<String>,
    /// Publication element digits, or `None` when unassigned.
    pub publication: Option<String>,
    /// Final check-digit character of `isbn13`.
    pub check_digit: String,
    /// `true` only when both group and registrant ranges match with at least one publication digit.
    pub assigned: bool,
    /// Two-letter ISO 639-1 code for single-language registration groups, or `None`.
    pub language: Option<&'static str>,
}

/// Registration group in a range snapshot.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Group {
    /// GS1 prefix (`"978"` or `"979"`).
    pub prefix: String,
    /// Registration group digits (such as `"0"` or `"627"`).
    pub group: String,
    /// International ISBN Agency name for the registration group.
    pub name: String,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub(crate) struct Rule {
    pub(crate) low: u32,
    pub(crate) high: u32,
    pub(crate) length: u8,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub(crate) struct GroupEntry {
    pub(crate) name: Box<str>,
    pub(crate) rules: Box<[Rule]>,
}

/// Immutable snapshot of the International ISBN Agency range table.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Ranges {
    source: Box<str>,
    serial: Box<str>,
    date: Box<str>,
    prefixes: BTreeMap<Box<str>, Box<[Rule]>>,
    groups: BTreeMap<Box<str>, GroupEntry>,
}

impl Ranges {
    pub(crate) fn new(
        source: String,
        serial: String,
        date: String,
        prefixes: BTreeMap<Box<str>, Box<[Rule]>>,
        groups: BTreeMap<Box<str>, GroupEntry>,
    ) -> Self {
        Self {
            source: source.into_boxed_str(),
            serial: serial.into_boxed_str(),
            date: date.into_boxed_str(),
            prefixes,
            groups,
        }
    }

    /// Returns the embedded International ISBN Agency range table snapshot.
    #[allow(clippy::should_implement_trait)]
    pub fn default() -> &'static Ranges {
        DEFAULT_RANGES.get_or_init(|| {
            Self::from_json(EMBEDDED_RANGES_JSON)
                .expect("bookland: embedded ranges.json must be valid")
        })
    }

    /// Parses a `ranges.json` payload into an immutable [`Ranges`] snapshot
    /// without mutating [`Ranges::default`].
    pub fn from_json(json: &str) -> Result<Ranges, RangesError> {
        parse_ranges_json(json)
    }

    /// Reads a `ranges.json` file from `path` and parses it into an immutable
    /// [`Ranges`] snapshot without mutating [`Ranges::default`].
    pub fn from_file(path: impl AsRef<Path>) -> Result<Ranges, RangesError> {
        let contents = fs::read_to_string(path).map_err(RangesError::io)?;
        Self::from_json(&contents)
    }

    /// Upstream URL recorded in the range snapshot.
    pub fn source(&self) -> &str {
        &self.source
    }

    /// International ISBN Agency message serial number recorded in the range snapshot.
    pub fn serial(&self) -> &str {
        &self.serial
    }

    /// International ISBN Agency message date recorded in the range snapshot.
    pub fn date(&self) -> &str {
        &self.date
    }

    /// Registration groups in this snapshot, sorted by prefix and then by group
    /// as strings, so `979-10` comes before `979-8`.
    pub fn groups(&self) -> Vec<Group> {
        self.groups
            .iter()
            .map(|(key, entry)| {
                let (prefix, group) = key.split_once('-').unwrap_or((key, ""));
                Group {
                    prefix: prefix.to_string(),
                    group: group.to_string(),
                    name: entry.name.to_string(),
                }
            })
            .collect()
    }

    /// Cleans `input` and separates an ISBN-13 or ISBN-10 into hyphenated
    /// segments using this range table.
    ///
    /// Unassigned ranges and non-ISBN inputs are returned cleaned and
    /// unhyphenated. Does not verify the check digit.
    pub fn hyphenate(&self, input: &str) -> String {
        let c = clean(input);
        let bytes = c.as_bytes();
        let mut buf12 = [0u8; 12];
        if is_isbn13_shaped(bytes) {
            buf12.copy_from_slice(&bytes[..12]);
        } else if is_isbn10_shaped(bytes) {
            buf12[..3].copy_from_slice(b"978");
            buf12[3..12].copy_from_slice(&bytes[..9]);
        } else {
            return c;
        }

        let prefix12 = std::str::from_utf8(&buf12).expect("ASCII digits");
        let Parts {
            prefix,
            group,
            registrant,
            publication,
            ..
        } = self.parts(prefix12);

        let (Some(grp), Some(reg), Some(pub_part)) = (group, registrant, publication) else {
            return c;
        };

        let check = &c[c.len() - 1..];
        if c.len() == 10 {
            format!("{grp}-{reg}-{pub_part}-{check}")
        } else {
            format!("{prefix}-{grp}-{reg}-{pub_part}-{check}")
        }
    }

    /// Parses and validates `input`, then decodes its canonical ISBN-13
    /// segments against this range table.
    ///
    /// Returns `None` for non-ISBN inputs and mistyped check digits.
    pub fn decode(&self, input: &str) -> Option<Decoded> {
        let isbn13 = parse(input).ok()?;
        let isbn10 = if isbn13.starts_with("978") {
            let mut s = String::with_capacity(10);
            s.push_str(&isbn13[3..12]);
            s.push(check_digit_10_unchecked(&isbn13.as_bytes()[3..12]));
            Some(s)
        } else {
            None
        };

        let prefix = isbn13[..3].to_string();
        let check_digit = isbn13[12..].to_string();
        let lang = language(&isbn13);

        let Parts {
            group,
            group_name,
            registrant,
            publication,
            ..
        } = self.parts(&isbn13[..12]);

        let Some(grp) = group else {
            return Some(Decoded {
                isbn13: isbn13.clone(),
                isbn10,
                hyphenated: isbn13,
                prefix,
                group: None,
                group_name: None,
                registrant: None,
                publication: None,
                check_digit,
                assigned: false,
                language: lang,
            });
        };

        let grp_string = grp.to_string();
        let grp_name_string = group_name.map(str::to_string);

        let (Some(reg), Some(pub_part)) = (registrant, publication) else {
            return Some(Decoded {
                isbn13: isbn13.clone(),
                isbn10,
                hyphenated: isbn13,
                prefix,
                group: Some(grp_string),
                group_name: grp_name_string,
                registrant: None,
                publication: None,
                check_digit,
                assigned: false,
                language: lang,
            });
        };

        let hyphenated = format!("{prefix}-{grp}-{reg}-{pub_part}-{check_digit}");
        let reg_string = reg.to_string();
        let pub_string = pub_part.to_string();
        Some(Decoded {
            isbn13,
            isbn10,
            hyphenated,
            prefix,
            group: Some(grp_string),
            group_name: grp_name_string,
            registrant: Some(reg_string),
            publication: Some(pub_string),
            check_digit,
            assigned: true,
            language: lang,
        })
    }

    fn parts<'a>(&'a self, prefix12: &'a str) -> Parts<'a> {
        let prefix = &prefix12[..3];
        let Some(prefix_rules) = self.prefixes.get(prefix) else {
            return Parts::unassigned(prefix);
        };
        let Some(grp) = match_part(prefix_rules, &prefix12[3..12]) else {
            return Parts::unassigned(prefix);
        };
        if grp.len() >= 9 {
            return Parts::unassigned(prefix);
        }

        let mut key_buf = [0u8; 16];
        let key_len = 3 + 1 + grp.len();
        key_buf[..3].copy_from_slice(prefix.as_bytes());
        key_buf[3] = b'-';
        key_buf[4..key_len].copy_from_slice(grp.as_bytes());
        let key = std::str::from_utf8(&key_buf[..key_len]).expect("ASCII group key");

        let Some(group_entry) = self.groups.get(key) else {
            return Parts::unassigned(prefix);
        };

        let rest = &prefix12[3 + grp.len()..12];
        let Some(reg) = match_part(&group_entry.rules, rest) else {
            return Parts {
                prefix,
                group: Some(grp),
                group_name: Some(&group_entry.name),
                registrant: None,
                publication: None,
            };
        };
        if reg.len() >= rest.len() {
            return Parts {
                prefix,
                group: Some(grp),
                group_name: Some(&group_entry.name),
                registrant: None,
                publication: None,
            };
        }

        Parts {
            prefix,
            group: Some(grp),
            group_name: Some(&group_entry.name),
            registrant: Some(reg),
            publication: Some(&rest[reg.len()..]),
        }
    }
}

struct Parts<'a> {
    prefix: &'a str,
    group: Option<&'a str>,
    group_name: Option<&'a str>,
    registrant: Option<&'a str>,
    publication: Option<&'a str>,
}

impl<'a> Parts<'a> {
    fn unassigned(prefix: &'a str) -> Self {
        Self {
            prefix,
            group: None,
            group_name: None,
            registrant: None,
            publication: None,
        }
    }
}

fn match_part<'a>(rules: &[Rule], digits: &'a str) -> Option<&'a str> {
    if rules.is_empty() || digits.is_empty() {
        return None;
    }
    let bytes = digits.as_bytes();
    let mut val: u32 = 0;
    for i in 0..7 {
        val *= 10;
        if i < bytes.len() {
            val += u32::from(bytes[i] - b'0');
        }
    }
    for rule in rules {
        if val >= rule.low && val <= rule.high {
            let len = usize::from(rule.length);
            if len > digits.len() {
                return None;
            }
            return Some(&digits[..len]);
        }
    }
    None
}

/// Cleans `input` and separates an ISBN-13 or ISBN-10 into hyphenated segments
/// using [`Ranges::default`].
///
/// Unassigned ranges and non-ISBN inputs are returned cleaned and unhyphenated.
/// Does not verify the check digit.
pub fn hyphenate(input: &str) -> String {
    Ranges::default().hyphenate(input)
}

/// Parses and validates `input`, then decodes its canonical ISBN-13 segments
/// using [`Ranges::default`].
///
/// Returns `None` for non-ISBN inputs and mistyped check digits.
pub fn decode(input: &str) -> Option<Decoded> {
    Ranges::default().decode(input)
}
