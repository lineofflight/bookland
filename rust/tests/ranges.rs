use std::error::Error;
use std::fs;
use std::path::PathBuf;
use std::thread;

use bookland::{
    decode, hyphenate, language, parse, to_10, to_13, valid, valid_10, valid_13, valid_check_digit,
    Decoded, Group, ParseError, Ranges, RangesError,
};

const CUSTOM_RANGES_JSON: &str = r#"{
  "source": "https://example.test/custom-ranges.xml",
  "serial": "custom-serial-001",
  "date": "Wed, 16 Dec 2026 00:00:00 UTC",
  "prefixes": {
    "978": [[0, 5999999, 1], [9990000, 9999999, 5]]
  },
  "groups": {
    "978-0": {
      "name": "Custom English",
      "ranges": [[0, 9999999, 4]]
    },
    "978-99992": {
      "name": "Full Length Registrant",
      "ranges": [[5000000, 5999999, 4]]
    }
  }
}"#;

#[test]
fn embedded_ranges_json_matches_root_byte_for_byte() {
    let manifest_dir = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
    let crate_ranges = fs::read(manifest_dir.join("ranges.json")).expect("read rust/ranges.json");
    let root_ranges = fs::read(manifest_dir.join("../ranges.json")).expect("read ../ranges.json");
    assert_eq!(
        crate_ranges, root_ranges,
        "rust/ranges.json must match root ../ranges.json byte-for-byte"
    );
}

#[test]
fn default_ranges_singleton_and_metadata() {
    let d1 = Ranges::default();
    let d2 = Ranges::default();
    assert!(
        std::ptr::eq(d1, d2),
        "Ranges::default() must return the same &'static Ranges instance"
    );
    assert_eq!(
        d1.source(),
        "https://www.isbn-international.org/export_rangemessage.xml"
    );
    assert!(!d1.serial().is_empty());
    assert!(!d1.date().is_empty());
}

#[test]
fn custom_ranges_from_json_does_not_mutate_default() {
    let custom = Ranges::from_json(CUSTOM_RANGES_JSON).expect("parse custom ranges");

    assert_eq!(custom.source(), "https://example.test/custom-ranges.xml");
    assert_eq!(custom.serial(), "custom-serial-001");
    assert_eq!(custom.date(), "Wed, 16 Dec 2026 00:00:00 UTC");

    // Custom ranges split 978-0 registrant at length 4, while default stays length 2.
    assert_eq!(custom.hyphenate("9780141439518"), "978-0-1414-3951-8");
    assert_eq!(custom.hyphenate("0141439513"), "0-1414-3951-3");
    assert_eq!(hyphenate("9780141439518"), "978-0-14-143951-8");
    assert_eq!(
        Ranges::default().hyphenate("9780141439518"),
        "978-0-14-143951-8"
    );

    let custom_decoded = custom.decode("9780141439518").expect("custom decode");
    assert_eq!(custom_decoded.group_name.as_deref(), Some("Custom English"));
    assert_eq!(custom_decoded.registrant.as_deref(), Some("1414"));
    assert_eq!(custom_decoded.publication.as_deref(), Some("3951"));
    assert!(custom_decoded.assigned);

    let default_decoded = decode("9780141439518").expect("default decode");
    assert_eq!(
        default_decoded.group_name.as_deref(),
        Some("English language")
    );
    assert_eq!(default_decoded.registrant.as_deref(), Some("14"));
    assert_eq!(default_decoded.publication.as_deref(), Some("143951"));
    assert!(default_decoded.assigned);

    // Prefix rule matches digit "3", but "978-3" is absent from custom groups.
    assert_eq!(custom.decode("9783161484100"), None);
    assert_eq!(custom.hyphenate("9783161484100"), "9783161484100");

    // Registrant rule of length 4 on 5-digit group 99992 leaves 0 publication digits.
    assert_eq!(custom.parse("9789999250009"), Err(ParseError::Unassigned));
    assert_eq!(custom.decode("9789999250009"), None);
    assert_eq!(custom.hyphenate("9789999250009"), "9789999250009");
}

#[test]
fn validity_follows_ranges() {
    let custom = Ranges::from_json(CUSTOM_RANGES_JSON).expect("parse custom ranges");

    // 978-3 is assigned in the default ranges but absent from the custom groups.
    let (german13, german10) = ("9783161484100", "316148410X");
    assert!(valid(german13) && valid_13(german13) && valid_10(german10));
    assert_eq!(parse(german13).as_deref(), Ok(german13));
    assert_eq!(to_13(german10).as_deref(), Some(german13));
    assert_eq!(to_10(german13).as_deref(), Some(german10));
    assert!(decode(german13).expect("default decode").assigned);

    assert!(!custom.valid(german13) && !custom.valid(german10));
    assert!(!custom.valid_13(german13) && !custom.valid_10(german10));
    assert!(valid_check_digit(german13) && valid_check_digit(german10));
    assert_eq!(custom.parse(german13), Err(ParseError::Unassigned));
    assert_eq!(custom.parse(german10), Err(ParseError::Unassigned));
    assert_eq!(custom.to_13(german10), None);
    assert_eq!(custom.to_10(german13), None);
    assert_eq!(custom.decode(german13), None);

    // 978-0 is assigned in both.
    let (english13, english10) = ("9780141439518", "0141439513");
    assert!(valid(english13) && valid_13(english13) && valid_10(english10));
    assert!(custom.valid(english13) && custom.valid_13(english13) && custom.valid_10(english10));
    assert!(!custom.valid_10(english13) && !custom.valid_13(english10));
    assert_eq!(custom.parse(english10).as_deref(), Ok(english13));
    assert_eq!(custom.to_13(english10).as_deref(), Some(english13));
    assert_eq!(custom.to_10(english13).as_deref(), Some(english10));
    assert_eq!(custom.to_10(english10).as_deref(), Some(english10));
    assert!(custom.decode(english13).expect("custom decode").assigned);
    assert_eq!(
        custom.parse("9780141439510"),
        Err(ParseError::CheckDigit {
            given: "9780141439510".to_string(),
            corrected: english13.to_string(),
            isbn13: english13.to_string(),
        })
    );

    // A wrong check digit outside the ranges is unassigned: no correction makes it an ISBN.
    assert_eq!(parse("9790006500018"), Err(ParseError::Unassigned));
    assert_eq!(custom.parse("9783161484109"), Err(ParseError::Unassigned));
}

#[test]
fn groups_are_listed_in_order() {
    let group = |prefix: &str, group: &str, name: &str| Group {
        prefix: prefix.to_string(),
        group: group.to_string(),
        name: name.to_string(),
    };
    let custom = Ranges::from_json(CUSTOM_RANGES_JSON).expect("parse custom ranges");
    assert_eq!(
        custom.groups(),
        [
            group("978", "0", "Custom English"),
            group("978", "99992", "Full Length Registrant"),
        ]
    );

    let keys: Vec<String> = Ranges::default()
        .groups()
        .iter()
        .map(|g| format!("{}-{}", g.prefix, g.group))
        .collect();
    let mut sorted = keys.clone();
    sorted.sort();
    assert_eq!(keys, sorted);
}

#[test]
fn ranges_from_file_and_io_errors() {
    let manifest_dir = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
    let loaded = Ranges::from_file(manifest_dir.join("ranges.json")).expect("from_file");
    assert_eq!(&loaded, Ranges::default());

    let tmp_path = std::env::temp_dir().join(format!(
        "bookland-rust-test-{}-{}.json",
        std::process::id(),
        "custom"
    ));
    fs::write(&tmp_path, CUSTOM_RANGES_JSON).expect("write temp ranges");
    let custom = Ranges::from_file(&tmp_path).expect("from_file custom");
    let _ = fs::remove_file(&tmp_path);
    assert_eq!(custom.hyphenate("0141439513"), "0-1414-3951-3");

    let missing_err =
        Ranges::from_file(manifest_dir.join("does-not-exist.json")).expect_err("missing file");
    assert!(!missing_err.to_string().is_empty());
    assert!(
        missing_err.source().is_some(),
        "I/O RangesError should expose underlying io::Error via Error::source"
    );
}

#[test]
fn ranges_from_json_handles_unicode_escapes_and_extra_fields() {
    let payload = r#"{
      "source": "https:\/\/example.test\/ranges.xml",
      "serial": "s-1",
      "date": "2026-12-16",
      "extra_meta": {"nested": [true, false, null, -12.5e+2, "emoji \uD83D\uDCD6"]},
      "prefixes": {"978": [[0, 9999999, 3]]},
      "groups": {
        "978-605": {
          "name": "T\u00fcrkiye",
          "ranges": [[0, 299999, 2]],
          "note": "ignored"
        }
      }
    }"#;
    let ranges = Ranges::from_json(payload).expect("parse unicode escape JSON");
    assert_eq!(ranges.source(), "https://example.test/ranges.xml");
    let decoded = ranges.decode("9786050000009").expect("decode 978-605");
    assert_eq!(decoded.group_name.as_deref(), Some("Türkiye"));
    assert_eq!(decoded.hyphenated, "978-605-00-0000-9");
}

#[test]
fn ranges_from_json_rejects_invalid_payloads() {
    let bad_payloads = [
        "",
        "{",
        "{}",
        r#"{"prefixes": {}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}"#,
        r#"{"prefixes": {"978": [[0,5999999,1]]}, "groups": {}}"#,
        r#"{"prefixes": {"978": [[0,5999999]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}"#,
        r#"{"prefixes": {"978": [[0,5999999,1,2]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}"#,
        r#"{"prefixes": {"978": [[-1,5999999,1]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}"#,
        r#"{"prefixes": {"978": [[6000000,5999999,1]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}"#,
        r#"{"prefixes": {"978": [[0,10000000,1]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}"#,
        r#"{"prefixes": {"978": [[0,5999999,0]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}"#,
        r#"{"prefixes": {"978": [[0,5999999,8]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}"#,
        r#"{"prefixes": {"978": [[01,5999999,1]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}"#,
        r#"{"prefixes": {"978": [[0,5999999.0,1]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}"#,
        r#"{"prefixes": {"978": [[0,5999999,1]]}, "groups": {"978-0": {"ranges": [[0,1999999,2]]}}}"#,
        r#"{"prefixes": {"978": [[0,5999999,1]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}} trailing"#,
        r#"{"prefixes": {"978": [[0,5999999,1]]}, "groups": {"978-0": {"name": "\uD800", "ranges": [[0,1999999,2]]}}}"#,
    ];

    for payload in bad_payloads {
        let err = Ranges::from_json(payload)
            .expect_err(&format!("payload should be rejected: {payload}"));
        assert!(!err.to_string().is_empty());
        assert!(err.source().is_none());
    }
}

#[test]
fn thread_safety_and_concurrent_access() {
    fn assert_send_sync<T: Send + Sync>() {}
    assert_send_sync::<Ranges>();
    assert_send_sync::<Decoded>();
    assert_send_sync::<ParseError>();
    assert_send_sync::<RangesError>();

    let custom = Ranges::from_json(CUSTOM_RANGES_JSON).expect("custom ranges");
    thread::scope(|s| {
        for _ in 0..8 {
            let custom_ref = &custom;
            s.spawn(move || {
                for _ in 0..50 {
                    assert!(!Ranges::default().serial().is_empty());
                    assert_eq!(hyphenate("9780141439518"), "978-0-14-143951-8");
                    assert_eq!(custom_ref.hyphenate("9780141439518"), "978-0-1414-3951-8");
                    assert_eq!(
                        decode("0-8044-2957-x").unwrap().isbn10.as_deref(),
                        Some("080442957X")
                    );
                    assert_eq!(
                        parse("ISBN 978-0-14-143951-8").as_deref(),
                        Ok("9780141439518")
                    );
                    assert_eq!(language("979-10-375-0000-7"), Some("fr"));
                }
            });
        }
    });
}
