package io.github.lineofflight.bookland;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.junit.jupiter.api.Assertions.fail;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import java.util.function.Consumer;
import java.util.function.Function;
import java.util.stream.Stream;
import org.junit.jupiter.api.DynamicTest;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.TestFactory;

/** Runs every case in the shared {@code spec/tests.json} conformance suite. */
class ConformanceTest {
  private static final Map<String, List<Map<String, Object>>> SPEC = load();

  @SuppressWarnings("unchecked")
  private static Map<String, List<Map<String, Object>>> load() {
    try {
      return (Map<String, List<Map<String, Object>>>)
          Json.parse(Files.readString(Path.of("..", "spec", "tests.json")));
    } catch (IOException e) {
      throw new IllegalStateException(e);
    }
  }

  private static Stream<DynamicTest> cases(String op, Consumer<Map<String, Object>> check) {
    List<Map<String, Object>> cases = SPEC.get(op);
    assertTrue(cases != null && !cases.isEmpty(), "no cases for " + op);
    return cases.stream()
        .map(c -> DynamicTest.dynamicTest(op + "(" + c.get("input") + ")", () -> check.accept(c)));
  }

  private static Stream<DynamicTest> expect(String op, Function<String, Object> fn) {
    return cases(
        op,
        c -> assertEquals(c.get("expected"), fn.apply((String) c.get("input")), "input " + c));
  }

  private static String orNull(Optional<String> value) {
    return value.orElse(null);
  }

  @Test
  void coversEveryOperation() {
    assertEquals(
        Set.of(
            "clean",
            "check_digit_10",
            "check_digit_13",
            "valid_10",
            "valid_13",
            "valid",
            "valid_check_digit",
            "parse",
            "to_13",
            "to_10",
            "hyphenate",
            "decode",
            "language",
            "groups"),
        SPEC.keySet());
  }

  @TestFactory
  Stream<DynamicTest> clean() {
    return expect("clean", Bookland::clean);
  }

  @TestFactory
  Stream<DynamicTest> checkDigit10() {
    return expect("check_digit_10", s -> orNull(Bookland.checkDigit10(s)));
  }

  @TestFactory
  Stream<DynamicTest> checkDigit13() {
    return expect("check_digit_13", s -> orNull(Bookland.checkDigit13(s)));
  }

  @TestFactory
  Stream<DynamicTest> valid10() {
    return expect("valid_10", Bookland::valid10);
  }

  @TestFactory
  Stream<DynamicTest> valid13() {
    return expect("valid_13", Bookland::valid13);
  }

  @TestFactory
  Stream<DynamicTest> valid() {
    return expect("valid", Bookland::valid);
  }

  @TestFactory
  Stream<DynamicTest> validCheckDigit() {
    return expect("valid_check_digit", Bookland::validCheckDigit);
  }

  @TestFactory
  Stream<DynamicTest> to13() {
    return expect("to_13", s -> orNull(Bookland.to13(s)));
  }

  @TestFactory
  Stream<DynamicTest> to10() {
    return expect("to_10", s -> orNull(Bookland.to10(s)));
  }

  @TestFactory
  Stream<DynamicTest> hyphenate() {
    return expect("hyphenate", Bookland::hyphenate);
  }

  @TestFactory
  Stream<DynamicTest> language() {
    return expect("language", s -> orNull(Bookland.language(s)));
  }

  @TestFactory
  Stream<DynamicTest> groups() {
    Map<String, String> names = new HashMap<>();
    Ranges.defaultRanges().groups().forEach(g -> names.put(g.prefix() + "-" + g.group(), g.name()));
    return expect("groups", names::get);
  }

  @TestFactory
  Stream<DynamicTest> parse() {
    return cases(
        "parse",
        c -> {
          String input = (String) c.get("input");
          switch ((String) c.get("status")) {
            case "valid" -> assertEquals(c.get("isbn13"), Bookland.parse(input));
            case "not_isbn" ->
                assertThrows(InvalidIsbnException.class, () -> Bookland.parse(input));
            case "unassigned" ->
                assertThrows(UnassignedIsbnException.class, () -> Bookland.parse(input));
            case "check_digit" -> {
              InvalidCheckDigitException e =
                  assertThrows(InvalidCheckDigitException.class, () -> Bookland.parse(input));
              assertEquals(c.get("given"), e.given());
              assertEquals(c.get("corrected"), e.corrected());
              assertEquals(c.get("isbn13"), e.isbn13());
            }
            default -> fail("unknown status " + c.get("status"));
          }
        });
  }

  @TestFactory
  Stream<DynamicTest> decode() {
    return expect(
        "decode",
        s ->
            Bookland.decode(s)
                .map(
                    d -> {
                      Map<String, Object> m = new HashMap<>();
                      m.put("isbn13", d.isbn13());
                      m.put("isbn10", d.isbn10());
                      m.put("hyphenated", d.hyphenated());
                      m.put("prefix", d.prefix());
                      m.put("group", d.group());
                      m.put("group_name", d.groupName());
                      m.put("registrant", d.registrant());
                      m.put("publication", d.publication());
                      m.put("check_digit", d.checkDigit());
                      m.put("assigned", d.assigned());
                      m.put("language", d.language());
                      return (Object) m;
                    })
                .orElse(null));
  }
}
