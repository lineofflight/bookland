use std::collections::BTreeMap;

use crate::ranges::{GroupEntry, Ranges, RangesError, Rule};

const MAX_SKIP_DEPTH: usize = 64;

pub(crate) fn parse_ranges_json(input: &str) -> Result<Ranges, RangesError> {
    let mut parser = Parser::new(input);
    let ranges = parser.parse_root()?;
    parser.skip_ws();
    if parser.pos != parser.bytes.len() {
        return Err(parser.err("trailing characters after JSON root"));
    }
    Ok(ranges)
}

struct Parser<'a> {
    input: &'a str,
    bytes: &'a [u8],
    pos: usize,
}

impl<'a> Parser<'a> {
    fn new(input: &'a str) -> Self {
        Self {
            input,
            bytes: input.as_bytes(),
            pos: 0,
        }
    }

    fn err(&self, msg: impl Into<String>) -> RangesError {
        RangesError::parse(format!("{} at byte {}", msg.into(), self.pos))
    }

    fn skip_ws(&mut self) {
        while self.pos < self.bytes.len() {
            match self.bytes[self.pos] {
                b' ' | b'\t' | b'\n' | b'\r' => self.pos += 1,
                _ => break,
            }
        }
    }

    fn peek(&mut self) -> Option<u8> {
        self.skip_ws();
        self.bytes.get(self.pos).copied()
    }

    fn expect_byte(&mut self, expected: u8) -> Result<(), RangesError> {
        self.skip_ws();
        match self.bytes.get(self.pos).copied() {
            Some(b) if b == expected => {
                self.pos += 1;
                Ok(())
            }
            Some(b) => Err(self.err(format!(
                "expected '{}', found '{}'",
                char::from(expected),
                char::from(b)
            ))),
            None => Err(self.err(format!(
                "unexpected end of input, expected '{}'",
                char::from(expected)
            ))),
        }
    }

    fn parse_root(&mut self) -> Result<Ranges, RangesError> {
        let mut source: Option<String> = None;
        let mut serial: Option<String> = None;
        let mut date: Option<String> = None;
        let mut prefixes: Option<BTreeMap<Box<str>, Box<[Rule]>>> = None;
        let mut groups: Option<BTreeMap<Box<str>, GroupEntry>> = None;

        self.parse_object(|key, p| match key {
            "source" => {
                if source.is_some() {
                    return Err(p.err("duplicate 'source' field"));
                }
                source = Some(p.parse_nullable_string()?);
                Ok(())
            }
            "serial" => {
                if serial.is_some() {
                    return Err(p.err("duplicate 'serial' field"));
                }
                serial = Some(p.parse_nullable_string()?);
                Ok(())
            }
            "date" => {
                if date.is_some() {
                    return Err(p.err("duplicate 'date' field"));
                }
                date = Some(p.parse_nullable_string()?);
                Ok(())
            }
            "prefixes" => {
                if prefixes.is_some() {
                    return Err(p.err("duplicate 'prefixes' field"));
                }
                prefixes = Some(p.parse_prefixes()?);
                Ok(())
            }
            "groups" => {
                if groups.is_some() {
                    return Err(p.err("duplicate 'groups' field"));
                }
                groups = Some(p.parse_groups()?);
                Ok(())
            }
            _ => p.skip_value(0),
        })?;

        let prefixes = match prefixes {
            Some(map) if !map.is_empty() => map,
            _ => {
                return Err(RangesError::parse(
                    "ranges payload must contain non-empty 'prefixes' and 'groups'",
                ))
            }
        };
        let groups = match groups {
            Some(map) if !map.is_empty() => map,
            _ => {
                return Err(RangesError::parse(
                    "ranges payload must contain non-empty 'prefixes' and 'groups'",
                ))
            }
        };

        Ok(Ranges::new(
            source.unwrap_or_default(),
            serial.unwrap_or_default(),
            date.unwrap_or_default(),
            prefixes,
            groups,
        ))
    }

    fn parse_prefixes(&mut self) -> Result<BTreeMap<Box<str>, Box<[Rule]>>, RangesError> {
        let mut map = BTreeMap::new();
        self.parse_object(|key, p| {
            if key.is_empty() {
                return Err(p.err("prefix key must not be empty"));
            }
            if map.contains_key(key) {
                return Err(p.err(format!("duplicate prefix key '{key}'")));
            }
            let rules = p.parse_rules()?;
            map.insert(key.into(), rules);
            Ok(())
        })?;
        Ok(map)
    }

    fn parse_groups(&mut self) -> Result<BTreeMap<Box<str>, GroupEntry>, RangesError> {
        let mut map = BTreeMap::new();
        self.parse_object(|key, p| {
            if key.is_empty() {
                return Err(p.err("group key must not be empty"));
            }
            if map.contains_key(key) {
                return Err(p.err(format!("duplicate group key '{key}'")));
            }
            let group = p.parse_group()?;
            map.insert(key.into(), group);
            Ok(())
        })?;
        Ok(map)
    }

    fn parse_group(&mut self) -> Result<GroupEntry, RangesError> {
        let mut name: Option<String> = None;
        let mut rules: Option<Box<[Rule]>> = None;

        self.parse_object(|key, p| match key {
            "name" => {
                if name.is_some() {
                    return Err(p.err("duplicate group 'name' field"));
                }
                name = Some(p.parse_string()?);
                Ok(())
            }
            "ranges" => {
                if rules.is_some() {
                    return Err(p.err("duplicate group 'ranges' field"));
                }
                if p.consume_null() {
                    rules = Some(Box::new([]));
                } else {
                    rules = Some(p.parse_rules()?);
                }
                Ok(())
            }
            _ => p.skip_value(0),
        })?;

        let Some(name) = name else {
            return Err(self.err("group entry missing 'name' string"));
        };
        Ok(GroupEntry {
            name: name.into_boxed_str(),
            rules: rules.unwrap_or_else(|| Box::new([])),
        })
    }

    fn parse_rules(&mut self) -> Result<Box<[Rule]>, RangesError> {
        let mut rules = Vec::new();
        self.parse_array(|p| {
            rules.push(p.parse_rule()?);
            Ok(())
        })?;
        Ok(rules.into_boxed_slice())
    }

    fn parse_rule(&mut self) -> Result<Rule, RangesError> {
        self.expect_byte(b'[')?;
        let low = self.parse_u32()?;
        self.expect_byte(b',')?;
        let high = self.parse_u32()?;
        self.expect_byte(b',')?;
        let length = self.parse_u32()?;
        self.expect_byte(b']')?;

        if high < low || high > 9_999_999 || !(1..=7).contains(&length) {
            return Err(self.err(format!("invalid range rule [{low},{high},{length}]")));
        }

        Ok(Rule {
            low,
            high,
            length: length as u8,
        })
    }

    fn parse_object<F>(&mut self, mut on_entry: F) -> Result<(), RangesError>
    where
        F: FnMut(&str, &mut Self) -> Result<(), RangesError>,
    {
        self.expect_byte(b'{')?;
        if self.peek() == Some(b'}') {
            self.pos += 1;
            return Ok(());
        }
        loop {
            let key = self.parse_string()?;
            self.expect_byte(b':')?;
            on_entry(&key, self)?;
            match self.peek() {
                Some(b',') => self.pos += 1,
                Some(b'}') => {
                    self.pos += 1;
                    return Ok(());
                }
                _ => return Err(self.err("expected ',' or '}' in object")),
            }
        }
    }

    fn parse_array<F>(&mut self, mut on_item: F) -> Result<(), RangesError>
    where
        F: FnMut(&mut Self) -> Result<(), RangesError>,
    {
        self.expect_byte(b'[')?;
        if self.peek() == Some(b']') {
            self.pos += 1;
            return Ok(());
        }
        loop {
            on_item(self)?;
            match self.peek() {
                Some(b',') => self.pos += 1,
                Some(b']') => {
                    self.pos += 1;
                    return Ok(());
                }
                _ => return Err(self.err("expected ',' or ']' in array")),
            }
        }
    }

    fn consume_null(&mut self) -> bool {
        self.skip_ws();
        if self.bytes[self.pos..].starts_with(b"null") {
            self.pos += 4;
            true
        } else {
            false
        }
    }

    fn parse_nullable_string(&mut self) -> Result<String, RangesError> {
        if self.consume_null() {
            Ok(String::new())
        } else {
            self.parse_string()
        }
    }

    fn parse_string(&mut self) -> Result<String, RangesError> {
        self.expect_byte(b'"')?;
        let mut out = String::new();
        let mut chunk_start = self.pos;

        while self.pos < self.bytes.len() {
            let b = self.bytes[self.pos];
            if b == b'"' {
                out.push_str(&self.input[chunk_start..self.pos]);
                self.pos += 1;
                return Ok(out);
            }
            if b == b'\\' {
                out.push_str(&self.input[chunk_start..self.pos]);
                self.pos += 1;
                let ch = self.parse_escape()?;
                out.push(ch);
                chunk_start = self.pos;
                continue;
            }
            if b < 0x20 {
                return Err(self.err("unescaped control character in string"));
            }
            self.pos += 1;
        }

        Err(self.err("unterminated string"))
    }

    fn parse_escape(&mut self) -> Result<char, RangesError> {
        let Some(esc) = self.bytes.get(self.pos).copied() else {
            return Err(self.err("unterminated escape sequence"));
        };
        self.pos += 1;
        match esc {
            b'"' => Ok('"'),
            b'\\' => Ok('\\'),
            b'/' => Ok('/'),
            b'b' => Ok('\u{0008}'),
            b'f' => Ok('\u{000C}'),
            b'n' => Ok('\n'),
            b'r' => Ok('\r'),
            b't' => Ok('\t'),
            b'u' => {
                let first = self.parse_hex4()?;
                if (0xD800..=0xDBFF).contains(&first) {
                    if !self.bytes[self.pos..].starts_with(b"\\u") {
                        return Err(self.err("unpaired UTF-16 high surrogate"));
                    }
                    self.pos += 2;
                    let second = self.parse_hex4()?;
                    if !(0xDC00..=0xDFFF).contains(&second) {
                        return Err(self.err("invalid UTF-16 low surrogate"));
                    }
                    let scalar =
                        0x10000 + ((u32::from(first - 0xD800)) << 10) + u32::from(second - 0xDC00);
                    char::from_u32(scalar).ok_or_else(|| self.err("invalid Unicode scalar"))
                } else if (0xDC00..=0xDFFF).contains(&first) {
                    Err(self.err("unpaired UTF-16 low surrogate"))
                } else {
                    char::from_u32(u32::from(first))
                        .ok_or_else(|| self.err("invalid Unicode scalar"))
                }
            }
            _ => Err(self.err("invalid string escape sequence")),
        }
    }

    fn parse_hex4(&mut self) -> Result<u16, RangesError> {
        if self.pos + 4 > self.bytes.len() {
            return Err(self.err("incomplete \\uXXXX escape"));
        }
        let mut val: u16 = 0;
        for _ in 0..4 {
            let b = self.bytes[self.pos];
            self.pos += 1;
            let digit = match b {
                b'0'..=b'9' => b - b'0',
                b'a'..=b'f' => b - b'a' + 10,
                b'A'..=b'F' => b - b'A' + 10,
                _ => return Err(self.err("invalid hex digit in \\uXXXX escape")),
            };
            val = (val << 4) | u16::from(digit);
        }
        Ok(val)
    }

    fn parse_u32(&mut self) -> Result<u32, RangesError> {
        self.skip_ws();
        let start = self.pos;
        let Some(&first) = self.bytes.get(self.pos) else {
            return Err(self.err("expected integer"));
        };
        if !first.is_ascii_digit() {
            return Err(self.err("expected non-negative integer"));
        }
        if first == b'0' {
            self.pos += 1;
            if let Some(&next) = self.bytes.get(self.pos) {
                if next.is_ascii_digit() || next == b'.' || next == b'e' || next == b'E' {
                    return Err(self.err("invalid integer format"));
                }
            }
            return Ok(0);
        }

        let mut val: u32 = 0;
        while let Some(&b) = self.bytes.get(self.pos) {
            if b.is_ascii_digit() {
                val = val
                    .checked_mul(10)
                    .and_then(|v| v.checked_add(u32::from(b - b'0')))
                    .ok_or_else(|| self.err("integer overflow"))?;
                self.pos += 1;
            } else if b == b'.' || b == b'e' || b == b'E' {
                return Err(self.err("expected integer, found floating-point number"));
            } else {
                break;
            }
        }
        debug_assert!(self.pos > start);
        Ok(val)
    }

    fn skip_value(&mut self, depth: usize) -> Result<(), RangesError> {
        if depth > MAX_SKIP_DEPTH {
            return Err(self.err("JSON nesting exceeds maximum depth"));
        }
        match self.peek() {
            Some(b'"') => {
                let _ = self.parse_string()?;
                Ok(())
            }
            Some(b'{') => self.parse_object(|_, p| p.skip_value(depth + 1)),
            Some(b'[') => self.parse_array(|p| p.skip_value(depth + 1)),
            Some(b't') => self.expect_literal(b"true"),
            Some(b'f') => self.expect_literal(b"false"),
            Some(b'n') => self.expect_literal(b"null"),
            Some(b'-' | b'0'..=b'9') => self.skip_number(),
            _ => Err(self.err("unexpected token in JSON value")),
        }
    }

    fn expect_literal(&mut self, lit: &[u8]) -> Result<(), RangesError> {
        self.skip_ws();
        if self.bytes[self.pos..].starts_with(lit) {
            self.pos += lit.len();
            Ok(())
        } else {
            Err(self.err("invalid JSON literal"))
        }
    }

    fn skip_number(&mut self) -> Result<(), RangesError> {
        self.skip_ws();
        if self.bytes.get(self.pos) == Some(&b'-') {
            self.pos += 1;
        }
        match self.bytes.get(self.pos).copied() {
            Some(b'0') => {
                self.pos += 1;
                if matches!(self.bytes.get(self.pos), Some(b'0'..=b'9')) {
                    return Err(self.err("leading zero in JSON number"));
                }
            }
            Some(b'1'..=b'9') => {
                self.pos += 1;
                while matches!(self.bytes.get(self.pos), Some(b'0'..=b'9')) {
                    self.pos += 1;
                }
            }
            _ => return Err(self.err("invalid JSON number")),
        }
        if self.bytes.get(self.pos) == Some(&b'.') {
            self.pos += 1;
            if !matches!(self.bytes.get(self.pos), Some(b'0'..=b'9')) {
                return Err(self.err("invalid fractional part in JSON number"));
            }
            while matches!(self.bytes.get(self.pos), Some(b'0'..=b'9')) {
                self.pos += 1;
            }
        }
        if matches!(self.bytes.get(self.pos), Some(b'e' | b'E')) {
            self.pos += 1;
            if matches!(self.bytes.get(self.pos), Some(b'+' | b'-')) {
                self.pos += 1;
            }
            if !matches!(self.bytes.get(self.pos), Some(b'0'..=b'9')) {
                return Err(self.err("invalid exponent in JSON number"));
            }
            while matches!(self.bytes.get(self.pos), Some(b'0'..=b'9')) {
                self.pos += 1;
            }
        }
        Ok(())
    }
}
