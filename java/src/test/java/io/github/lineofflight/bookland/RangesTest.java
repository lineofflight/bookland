package io.github.lineofflight.bookland;

import static org.junit.jupiter.api.Assertions.assertArrayEquals;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertSame;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.io.IOException;
import java.io.InputStream;
import java.lang.reflect.Modifier;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;
import java.util.Optional;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

class RangesTest {
  private static final String CUSTOM =
      """
      {
        "source": "https://example.test/custom-ranges.xml",
        "serial": "custom-serial-001",
        "date": "Wed, 16 Dec 2026 00:00:00 UTC",
        "prefixes": {"978": [[0, 5999999, 1], [9990000, 9999999, 5]]},
        "groups": {
          "978-0": {"name": "Custom English", "ranges": [[0, 9999999, 4]]},
          "978-99992": {"name": "Full Length Registrant", "ranges": [[5000000, 5999999, 4]]}
        }
      }
      """;

  @Test
  void embeddedRangesMatchRootByteForByte() throws IOException {
    byte[] root = Files.readAllBytes(Path.of("..", "ranges.json"));
    byte[] copy =
        Files.readAllBytes(
            Path.of("src/main/resources/io/github/lineofflight/bookland/ranges.json"));
    assertArrayEquals(root, copy, "java ranges.json must match root ../ranges.json");
    try (InputStream in = Ranges.class.getResourceAsStream("ranges.json")) {
      assertArrayEquals(root, in.readAllBytes(), "classpath ranges.json must match root");
    }
  }

  @Test
  void defaultRangesIsSingletonWithMetadata() {
    Ranges ranges = Ranges.defaultRanges();
    assertSame(ranges, Ranges.defaultRanges());
    assertEquals("https://www.isbn-international.org/export_rangemessage.xml", ranges.source());
    assertFalse(ranges.serial().isEmpty());
    assertFalse(ranges.date().isEmpty());
  }

  @Test
  void customRangesDoNotMutateDefault() {
    Ranges custom = Ranges.fromJson(CUSTOM);
    assertEquals("https://example.test/custom-ranges.xml", custom.source());
    assertEquals("custom-serial-001", custom.serial());
    assertEquals("Wed, 16 Dec 2026 00:00:00 UTC", custom.date());

    assertEquals("978-0-1414-3951-8", custom.hyphenate("9780141439518"));
    assertEquals("0-1414-3951-3", custom.hyphenate("0141439513"));
    assertEquals("978-0-14-143951-8", Bookland.hyphenate("9780141439518"));

    Isbn decoded = custom.decode("9780141439518").orElseThrow();
    assertEquals("Custom English", decoded.groupName());
    assertEquals("1414", decoded.registrant());
    assertEquals("3951", decoded.publication());
    assertEquals("14", Bookland.decode("9780141439518").orElseThrow().registrant());

    // The prefix rule matches group 3, but the custom groups lack 978-3.
    assertEquals(Optional.empty(), custom.decode("9783161484100"));
    assertEquals("9783161484100", custom.hyphenate("9783161484100"));

    // A four-digit registrant in the five-digit group 99992 leaves no publication digit.
    assertEquals(Optional.empty(), custom.decode("9789999250009"));
    assertEquals("9789999250009", custom.hyphenate("9789999250009"));
  }

  @Test
  void validityFollowsRanges() {
    Ranges custom = Ranges.fromJson(CUSTOM);

    // 978-3 is assigned in the default ranges but absent from the custom groups.
    String german13 = "9783161484100";
    String german10 = "316148410X";
    assertTrue(Bookland.valid(german13));
    assertTrue(Bookland.valid13(german13));
    assertTrue(Bookland.valid10(german10));
    assertEquals(german13, Bookland.parse(german10));
    assertFalse(custom.valid(german13));
    assertFalse(custom.valid(german10));
    assertFalse(custom.valid13(german13));
    assertFalse(custom.valid10(german10));
    assertTrue(Bookland.validCheckDigit(german13));
    assertTrue(Bookland.validCheckDigit(german10));
    assertThrows(UnassignedIsbnException.class, () -> custom.parse(german13));
    assertThrows(UnassignedIsbnException.class, () -> custom.parse(german10));
    assertEquals(Optional.empty(), custom.to13(german10));
    assertEquals(Optional.empty(), custom.to10(german13));
    assertEquals(Optional.empty(), custom.decode(german13));

    // 978-0 is assigned in both.
    assertEquals("9780141439518", custom.parse("0141439513"));
    assertTrue(custom.valid("9780141439518"));
    assertTrue(custom.valid13("9780141439518"));
    assertTrue(custom.valid10("0141439513"));
    assertFalse(custom.valid10("9780141439518"));
    assertFalse(custom.valid13("0141439513"));
    assertEquals(Optional.of("9780141439518"), custom.to13("0141439513"));
    assertEquals(Optional.of("0141439513"), custom.to10("9780141439518"));
    assertTrue(Bookland.valid("9780141439518"));
    InvalidCheckDigitException badCheckDigit =
        assertThrows(InvalidCheckDigitException.class, () -> custom.parse("9780141439510"));
    assertEquals("9780141439518", badCheckDigit.corrected());

    // A wrong check digit outside the ranges is unassigned: no correction makes it an ISBN.
    assertThrows(UnassignedIsbnException.class, () -> Bookland.parse("9790006500018"));
    assertThrows(UnassignedIsbnException.class, () -> custom.parse("9783161484101"));
  }

  @Test
  void groupsAreListedInOrder() {
    assertEquals(
        List.of(
            new Group("978", "0", "Custom English"),
            new Group("978", "99992", "Full Length Registrant")),
        Ranges.fromJson(CUSTOM).groups());

    List<String> keys =
        Ranges.defaultRanges().groups().stream().map(g -> g.prefix() + "-" + g.group()).toList();
    assertEquals(keys.stream().sorted().toList(), keys);
  }

  @Test
  void fromFile(@TempDir Path dir) throws IOException {
    Ranges embedded = Ranges.fromFile(Path.of("..", "ranges.json"));
    assertEquals(Ranges.defaultRanges().serial(), embedded.serial());
    assertEquals("978-0-14-143951-8", embedded.hyphenate("9780141439518"));

    Path path = dir.resolve("ranges.json");
    Files.writeString(path, CUSTOM);
    assertEquals("0-1414-3951-3", Ranges.fromFile(path).hyphenate("0141439513"));

    assertThrows(IOException.class, () -> Ranges.fromFile(dir.resolve("missing.json")));
  }

  @Test
  void fromJsonHandlesEscapesAndExtraFields() {
    Ranges ranges =
        Ranges.fromJson(
            """
            {
              "source": "https:\\/\\/example.test\\/ranges.xml",
              "serial": null,
              "extra": {"nested": [true, false, null, -12.5e+2, "emoji \\uD83D\\uDCD6"]},
              "prefixes": {"978": [[0, 9999999, 3]]},
              "groups": {"978-605": {"name": "T\\u00fcrkiye", "ranges": [[0, 299999, 2]], "x": 1}}
            }
            """);
    assertEquals("https://example.test/ranges.xml", ranges.source());
    assertEquals("", ranges.serial());
    assertEquals("", ranges.date());
    assertEquals("Türkiye", ranges.decode("9786050000009").orElseThrow().groupName());
  }

  @Test
  void fromJsonRejectsInvalidPayloads() {
    for (String json :
        List.of(
            "",
            "[]",
            "{}",
            "{\"prefixes\": {}, \"groups\": {}}",
            "{\"prefixes\": {\"978\": [[0, 1, 1]]}, \"groups\": {}}",
            "{\"prefixes\": {\"978\": [[1, 0, 1]]}, \"groups\": {\"978-0\": {\"name\": \"x\"}}}",
            "{\"prefixes\": {\"978\": [[0, 1, 8]]}, \"groups\": {\"978-0\": {\"name\": \"x\"}}}",
            "{\"prefixes\": {\"978\": [[0, 1, 1]]}, \"groups\": {\"978-0\": {}}}",
            "{\"prefixes\": {\"978\": [[0, 1.5, 1]]}, \"groups\": {\"978-0\": {\"name\": \"x\"}}}",
            "{\"prefixes\": {\"978\": [], \"978\": []}, \"groups\": {}}",
            "{\"prefixes\": {\"978\": [[0, 1, 1]]}, \"groups\": {\"978-0\": {\"name\": \"x\"}}} x",
            "[".repeat(10_000))) {
      assertThrows(BooklandException.class, () -> Ranges.fromJson(json), json);
    }
  }

  @Test
  void typesAreImmutable() {
    for (Class<?> type : List.of(Bookland.class, Ranges.class, Isbn.class)) {
      assertTrue(Modifier.isFinal(type.getModifiers()), type + " must be final");
      for (var field : type.getDeclaredFields()) {
        assertTrue(Modifier.isFinal(field.getModifiers()), field + " must be final");
      }
    }
    assertTrue(Isbn.class.isRecord());
  }

  @Test
  void isbnToStringIsIsbn13() {
    Isbn isbn = Bookland.decode("0-14-143951-3").orElseThrow();
    assertEquals("9780141439518", isbn.toString());
    assertEquals("0141439513", isbn.isbn10());
    assertNull(Bookland.decode("9798886451740").orElseThrow().isbn10());
  }

  @Test
  void isbnRequiresItsParts() {
    Isbn isbn = Bookland.decode("9798886451740").orElseThrow();
    assertEquals(
        isbn,
        new Isbn(
            "9798886451740", null, "979-8-88645-174-0", "979", "8", isbn.groupName(), "88645",
            "174", "0", "en"));
    assertThrows(
        NullPointerException.class,
        () ->
            new Isbn(
                "9786270000001", "6270000009", "9786270000001", "978", "627", "Pakistan", null,
                null, "1", null));
    assertThrows(
        NullPointerException.class,
        () ->
            new Isbn(
                "9786990000008", "6990000007", "9786990000008", "978", null, null, "0", "0", "8",
                null));
  }

  @Test
  void checkDigitExceptionMessage() {
    InvalidCheckDigitException e =
        assertThrows(InvalidCheckDigitException.class, () -> Bookland.parse("0-8044-2957-3"));
    assertEquals("bad check digit: 0804429573 should end in X", e.getMessage());
    assertTrue(e instanceof BooklandException);
    InvalidIsbnException notIsbn =
        assertThrows(InvalidIsbnException.class, () -> Bookland.parse("x"));
    assertEquals("not an ISBN", notIsbn.getMessage());
    UnassignedIsbnException unassigned =
        assertThrows(UnassignedIsbnException.class, () -> Bookland.parse("9790006500017"));
    assertEquals("unassigned ISBN", unassigned.getMessage());
    assertTrue(BooklandException.class.isAssignableFrom(UnassignedIsbnException.class));
    assertFalse(InvalidIsbnException.class.isAssignableFrom(UnassignedIsbnException.class));
  }

  @Test
  void threadSafe() throws Exception {
    ExecutorService pool = Executors.newFixedThreadPool(8);
    try {
      List<Future<String>> results = new ArrayList<>();
      for (int i = 0; i < 64; i++) {
        results.add(
            pool.submit(
                () ->
                    Ranges.defaultRanges().hyphenate("9780141439518")
                        + Bookland.decode("0141439513").orElseThrow().hyphenated()));
      }
      for (Future<String> result : results) {
        assertEquals("978-0-14-143951-8978-0-14-143951-8", result.get());
      }
    } finally {
      pool.shutdown();
    }
  }
}
