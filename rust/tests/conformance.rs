use std::collections::BTreeMap;
use std::error::Error;
use std::fs;
use std::path::PathBuf;

use bookland::{
    check_digit_10, check_digit_13, clean, decode, hyphenate, language, parse, to_10, to_13, valid,
    valid_10, valid_13, valid_check_digit, Decoded, ParseError, Ranges,
};

#[derive(Debug, Clone, PartialEq)]
enum Json {
    Null,
    Bool(bool),
    Str(String),
    Array(Vec<Json>),
    Object(BTreeMap<String, Json>),
}

impl Json {
    fn as_object(&self) -> &BTreeMap<String, Json> {
        match self {
            Json::Object(map) => map,
            other => panic!("expected JSON object, got {other:?}"),
        }
    }

    fn as_array(&self) -> &[Json] {
        match self {
            Json::Array(items) => items,
            other => panic!("expected JSON array, got {other:?}"),
        }
    }

    fn as_str(&self) -> &str {
        match self {
            Json::Str(s) => s,
            other => panic!("expected JSON string, got {other:?}"),
        }
    }

    fn as_opt_str(&self) -> Option<&str> {
        match self {
            Json::Null => None,
            Json::Str(s) => Some(s),
            other => panic!("expected nullable JSON string, got {other:?}"),
        }
    }

    fn as_bool(&self) -> bool {
        match self {
            Json::Bool(b) => *b,
            other => panic!("expected JSON bool, got {other:?}"),
        }
    }
}

struct JsonReader<'a> {
    input: &'a str,
    bytes: &'a [u8],
    pos: usize,
}

impl<'a> JsonReader<'a> {
    fn parse(input: &'a str) -> Json {
        let mut r = Self {
            input,
            bytes: input.as_bytes(),
            pos: 0,
        };
        let val = r.parse_value();
        r.skip_ws();
        assert_eq!(r.pos, r.bytes.len(), "trailing bytes in JSON");
        val
    }

    fn skip_ws(&mut self) {
        while self.pos < self.bytes.len()
            && matches!(self.bytes[self.pos], b' ' | b'\t' | b'\n' | b'\r')
        {
            self.pos += 1;
        }
    }

    fn parse_value(&mut self) -> Json {
        self.skip_ws();
        match self.bytes[self.pos] {
            b'n' => {
                assert!(self.bytes[self.pos..].starts_with(b"null"));
                self.pos += 4;
                Json::Null
            }
            b't' => {
                assert!(self.bytes[self.pos..].starts_with(b"true"));
                self.pos += 4;
                Json::Bool(true)
            }
            b'f' => {
                assert!(self.bytes[self.pos..].starts_with(b"false"));
                self.pos += 5;
                Json::Bool(false)
            }
            b'"' => Json::Str(self.parse_string()),
            b'[' => self.parse_array(),
            b'{' => self.parse_object(),
            other => panic!(
                "unexpected JSON token '{}' at {}",
                char::from(other),
                self.pos
            ),
        }
    }

    fn parse_array(&mut self) -> Json {
        self.pos += 1;
        self.skip_ws();
        let mut items = Vec::new();
        if self.bytes[self.pos] == b']' {
            self.pos += 1;
            return Json::Array(items);
        }
        loop {
            items.push(self.parse_value());
            self.skip_ws();
            match self.bytes[self.pos] {
                b',' => self.pos += 1,
                b']' => {
                    self.pos += 1;
                    return Json::Array(items);
                }
                b => panic!("expected ',' or ']', got '{}'", char::from(b)),
            }
        }
    }

    fn parse_object(&mut self) -> Json {
        self.pos += 1;
        self.skip_ws();
        let mut map = BTreeMap::new();
        if self.bytes[self.pos] == b'}' {
            self.pos += 1;
            return Json::Object(map);
        }
        loop {
            self.skip_ws();
            let key = self.parse_string();
            self.skip_ws();
            assert_eq!(self.bytes[self.pos], b':');
            self.pos += 1;
            let val = self.parse_value();
            assert!(map.insert(key, val).is_none(), "duplicate JSON key");
            self.skip_ws();
            match self.bytes[self.pos] {
                b',' => self.pos += 1,
                b'}' => {
                    self.pos += 1;
                    return Json::Object(map);
                }
                b => panic!("expected ',' or '}}', got '{}'", char::from(b)),
            }
        }
    }

    fn parse_string(&mut self) -> String {
        assert_eq!(self.bytes[self.pos], b'"');
        self.pos += 1;
        let mut out = String::new();
        let mut start = self.pos;
        while self.pos < self.bytes.len() {
            match self.bytes[self.pos] {
                b'"' => {
                    out.push_str(&self.input[start..self.pos]);
                    self.pos += 1;
                    return out;
                }
                b'\\' => {
                    out.push_str(&self.input[start..self.pos]);
                    self.pos += 1;
                    let esc = self.bytes[self.pos];
                    self.pos += 1;
                    let ch = match esc {
                        b'"' => '"',
                        b'\\' => '\\',
                        b'/' => '/',
                        b'b' => '\u{0008}',
                        b'f' => '\u{000C}',
                        b'n' => '\n',
                        b'r' => '\r',
                        b't' => '\t',
                        b'u' => {
                            let code = self.parse_hex4();
                            if (0xD800..=0xDBFF).contains(&code) {
                                assert!(self.bytes[self.pos..].starts_with(b"\\u"));
                                self.pos += 2;
                                let low = self.parse_hex4();
                                assert!((0xDC00..=0xDFFF).contains(&low));
                                let scalar = 0x10000
                                    + (u32::from(code - 0xD800) << 10)
                                    + u32::from(low - 0xDC00);
                                char::from_u32(scalar).unwrap()
                            } else {
                                char::from_u32(u32::from(code)).unwrap()
                            }
                        }
                        other => panic!("unsupported escape \\{}", char::from(other)),
                    };
                    out.push(ch);
                    start = self.pos;
                }
                _ => self.pos += 1,
            }
        }
        panic!("unterminated string");
    }

    fn parse_hex4(&mut self) -> u16 {
        let hex = &self.input[self.pos..self.pos + 4];
        self.pos += 4;
        u16::from_str_radix(hex, 16).unwrap()
    }
}

fn spec_path() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../spec/tests.json")
}

#[test]
fn conformance_suite() {
    let raw = fs::read_to_string(spec_path()).expect("read ../spec/tests.json");
    let root = JsonReader::parse(&raw);
    let suite = root.as_object();

    let expected_sections = [
        "check_digit_10",
        "check_digit_13",
        "clean",
        "decode",
        "groups",
        "hyphenate",
        "language",
        "parse",
        "to_10",
        "to_13",
        "valid",
        "valid_10",
        "valid_13",
        "valid_check_digit",
    ];
    let actual_sections: Vec<&str> = suite.keys().map(String::as_str).collect();
    assert_eq!(actual_sections, expected_sections);

    // clean
    let clean_cases = suite["clean"].as_array();
    assert!(!clean_cases.is_empty());
    for tc in clean_cases {
        let obj = tc.as_object();
        let input = obj["input"].as_str();
        let expected = obj["expected"].as_str();
        assert_eq!(clean(input), expected, "clean({input:?})");
    }

    // check_digit_10
    let cd10_cases = suite["check_digit_10"].as_array();
    assert!(!cd10_cases.is_empty());
    for tc in cd10_cases {
        let obj = tc.as_object();
        let input = obj["input"].as_str();
        let expected = obj["expected"].as_opt_str().map(|s| {
            let mut chars = s.chars();
            let ch = chars.next().expect("non-empty check digit");
            assert!(chars.next().is_none(), "single-char check digit");
            ch
        });
        assert_eq!(check_digit_10(input), expected, "check_digit_10({input:?})");
    }

    // check_digit_13
    let cd13_cases = suite["check_digit_13"].as_array();
    assert!(!cd13_cases.is_empty());
    for tc in cd13_cases {
        let obj = tc.as_object();
        let input = obj["input"].as_str();
        let expected = obj["expected"].as_opt_str().map(|s| {
            let mut chars = s.chars();
            let ch = chars.next().expect("non-empty check digit");
            assert!(chars.next().is_none(), "single-char check digit");
            ch
        });
        assert_eq!(check_digit_13(input), expected, "check_digit_13({input:?})");
    }

    // valid_10
    let v10_cases = suite["valid_10"].as_array();
    assert!(!v10_cases.is_empty());
    for tc in v10_cases {
        let obj = tc.as_object();
        let input = obj["input"].as_str();
        let expected = obj["expected"].as_bool();
        assert_eq!(valid_10(input), expected, "valid_10({input:?})");
    }

    // valid_13
    let v13_cases = suite["valid_13"].as_array();
    assert!(!v13_cases.is_empty());
    for tc in v13_cases {
        let obj = tc.as_object();
        let input = obj["input"].as_str();
        let expected = obj["expected"].as_bool();
        assert_eq!(valid_13(input), expected, "valid_13({input:?})");
    }

    // valid
    let v_cases = suite["valid"].as_array();
    assert!(!v_cases.is_empty());
    for tc in v_cases {
        let obj = tc.as_object();
        let input = obj["input"].as_str();
        let expected = obj["expected"].as_bool();
        assert_eq!(valid(input), expected, "valid({input:?})");
    }

    // valid_check_digit
    let vcd_cases = suite["valid_check_digit"].as_array();
    assert!(!vcd_cases.is_empty());
    for tc in vcd_cases {
        let obj = tc.as_object();
        let input = obj["input"].as_str();
        let expected = obj["expected"].as_bool();
        assert_eq!(
            valid_check_digit(input),
            expected,
            "valid_check_digit({input:?})"
        );
    }

    // parse
    let parse_cases = suite["parse"].as_array();
    assert!(!parse_cases.is_empty());
    for tc in parse_cases {
        let obj = tc.as_object();
        let input = obj["input"].as_str();
        let status = obj["status"].as_str();
        assert_eq!(
            parse(input),
            Ranges::default().parse(input),
            "parse vs Ranges::default().parse for {input:?}"
        );
        match status {
            "valid" => {
                let want = obj["isbn13"].as_str();
                assert_eq!(parse(input), Ok(want.to_string()), "parse({input:?})");
            }
            "not_isbn" => {
                let err = parse(input).expect_err(&format!("parse({input:?}) should fail"));
                assert_eq!(err, ParseError::NotIsbn, "parse({input:?})");
                assert_eq!(err.to_string(), "not an ISBN");
                let _: &dyn Error = &err;
            }
            "unassigned" => {
                let err = parse(input).expect_err(&format!("parse({input:?}) should fail"));
                assert_eq!(err, ParseError::Unassigned, "parse({input:?})");
                assert_eq!(err.to_string(), "unassigned ISBN");
                let _: &dyn Error = &err;
            }
            "check_digit" => {
                let want_given = obj["given"].as_str().to_string();
                let want_corrected = obj["corrected"].as_str().to_string();
                let want_isbn13 = obj["isbn13"].as_str().to_string();
                let err = parse(input).expect_err(&format!("parse({input:?}) should fail"));
                assert!(
                    !err.to_string().is_empty(),
                    "Display for CheckDigit error must not be empty"
                );
                assert_eq!(
                    err,
                    ParseError::CheckDigit {
                        given: want_given,
                        corrected: want_corrected,
                        isbn13: want_isbn13,
                    },
                    "parse({input:?})"
                );
            }
            other => panic!("unknown parse status {other:?}"),
        }
    }

    // to_13
    let to13_cases = suite["to_13"].as_array();
    assert!(!to13_cases.is_empty());
    for tc in to13_cases {
        let obj = tc.as_object();
        let input = obj["input"].as_str();
        let expected = obj["expected"].as_opt_str().map(str::to_string);
        assert_eq!(to_13(input), expected, "to_13({input:?})");
    }

    // to_10
    let to10_cases = suite["to_10"].as_array();
    assert!(!to10_cases.is_empty());
    for tc in to10_cases {
        let obj = tc.as_object();
        let input = obj["input"].as_str();
        let expected = obj["expected"].as_opt_str().map(str::to_string);
        assert_eq!(to_10(input), expected, "to_10({input:?})");
    }

    // hyphenate
    let hyph_cases = suite["hyphenate"].as_array();
    assert!(!hyph_cases.is_empty());
    for tc in hyph_cases {
        let obj = tc.as_object();
        let input = obj["input"].as_str();
        let expected = obj["expected"].as_str();
        assert_eq!(hyphenate(input), expected, "hyphenate({input:?})");
        assert_eq!(
            Ranges::default().hyphenate(input),
            expected,
            "Ranges::default().hyphenate({input:?})"
        );
    }

    // decode
    let decode_cases = suite["decode"].as_array();
    assert!(!decode_cases.is_empty());
    for tc in decode_cases {
        let obj = tc.as_object();
        let input = obj["input"].as_str();
        let got = decode(input);
        assert_eq!(
            got,
            Ranges::default().decode(input),
            "decode vs Ranges::default().decode for {input:?}"
        );

        match &obj["expected"] {
            Json::Null => assert_eq!(got, None, "decode({input:?})"),
            expected_val => {
                let exp = expected_val.as_object();
                let actual = got.unwrap_or_else(|| panic!("decode({input:?}) returned None"));
                assert_eq!(actual.isbn13, exp["isbn13"].as_str());
                assert_eq!(actual.isbn10.as_deref(), exp["isbn10"].as_opt_str());
                assert_eq!(actual.hyphenated, exp["hyphenated"].as_str());
                assert_eq!(actual.prefix, exp["prefix"].as_str());
                assert_eq!(actual.group.as_deref(), exp["group"].as_opt_str());
                assert_eq!(actual.group_name.as_deref(), exp["group_name"].as_opt_str());
                assert_eq!(actual.registrant.as_deref(), exp["registrant"].as_opt_str());
                assert_eq!(
                    actual.publication.as_deref(),
                    exp["publication"].as_opt_str()
                );
                assert_eq!(actual.check_digit, exp["check_digit"].as_str());
                assert_eq!(actual.assigned, exp["assigned"].as_bool());
                assert_eq!(actual.language, exp["language"].as_opt_str());

                let _: Decoded = actual;
            }
        }
    }

    // language
    let lang_cases = suite["language"].as_array();
    assert!(!lang_cases.is_empty());
    for tc in lang_cases {
        let obj = tc.as_object();
        let input = obj["input"].as_str();
        let expected = obj["expected"].as_opt_str();
        assert_eq!(language(input), expected, "language({input:?})");
    }

    // groups
    let group_cases = suite["groups"].as_array();
    assert!(!group_cases.is_empty());
    let names: BTreeMap<String, String> = Ranges::default()
        .groups()
        .into_iter()
        .map(|g| (format!("{}-{}", g.prefix, g.group), g.name))
        .collect();
    for tc in group_cases {
        let obj = tc.as_object();
        let input = obj["input"].as_str();
        let expected = obj["expected"].as_opt_str();
        assert_eq!(
            names.get(input).map(String::as_str),
            expected,
            "groups {input:?}"
        );
    }
}
