# Bookland for Java

Immutable, offline ISBN-10 and ISBN-13 library for Java 17+ and other JVM languages, including Kotlin, Scala, Clojure, and Android. Bookland has zero runtime dependencies and embeds a snapshot of the International ISBN Agency range table for offline validation, hyphenation, and structural decoding, with an explicit JSON loader when you want to supply a newer snapshot without mutating global state.

For live book metadata, edition records, and library catalogue lookups, see [isbn.io](https://isbn.io).

## Installation

Maven:

```xml
<dependency>
  <groupId>io.github.lineofflight</groupId>
  <artifactId>bookland</artifactId>
  <version>2.0.0</version>
</dependency>
```

Gradle:

```kotlin
implementation("io.github.lineofflight:bookland:2.0.0")
```

## Usage

```java
import io.github.lineofflight.bookland.Bookland;
import io.github.lineofflight.bookland.Isbn;

Bookland.valid("ISBN 978-0-14-143951-8");          // true
Bookland.parse("0-8044-2957-x");                   // "9780804429573"
Bookland.to13("0141439513");                       // Optional[9780141439518]
Bookland.to10("978-0-8044-2957-3");                // Optional[080442957X]
Bookland.hyphenate("0141439513");                  // "0-14-143951-3"
Bookland.language("979-10-375-0000-7");            // Optional[fr]

Isbn info = Bookland.decode("ISBN 978-0-14-143951-8").orElseThrow();
info.isbn13();       // "9780141439518"
info.isbn10();       // "0141439513"
info.hyphenated();   // "978-0-14-143951-8"
info.prefix();       // "978"
info.group();        // "0"
info.groupName();    // "English language"
info.registrant();   // "14"
info.publication();  // "143951"
info.checkDigit();   // "8"
info.assigned();     // true
info.language();     // "en"
```

`Isbn` is a record. `isbn10` and `language` are `null` when absent, and `toString()` returns `isbn13`. Only an ISBN in an assigned range decodes, so `assigned()` is always `true`.

### Validation

```java
Bookland.valid("978-0-14-143951-8");            // true
Bookland.valid10("0-8044-2957-x");              // true
Bookland.valid13("9798886451740");              // true
Bookland.valid("979-0-0065-0001-7");            // false, an ISMN
Bookland.validCheckDigit("979-0-0065-0001-7");  // true
```

A number is valid only when it has the right check digit and falls in a range the International ISBN Agency has assigned. Unassigned numbers, such as `979-0` ISMNs for printed music, are not ISBNs. Validity therefore depends on the range snapshot: a number in a newly assigned range is invalid until you update the package or load a fresher `ranges.json`. `validCheckDigit` checks shape and check digit alone.

### Check Digits and Cleaning

```java
Bookland.clean("ISBN-10: 0-8044-2957-x");  // "080442957X"
Bookland.checkDigit10("080442957");        // Optional[X]
Bookland.checkDigit13("978014143951");     // Optional[8]
```

### Errors

Bad check digits are never silently repaired. `Bookland.parse` throws `InvalidIsbnException` when the input is not shaped like an ISBN, `UnassignedIsbnException` when it is outside the assigned ranges, and `InvalidCheckDigitException` with `given()`, `corrected()`, and canonical `isbn13()` when it is inside one with the wrong check digit. A correction is therefore always a valid ISBN. All three extend `BooklandException`, an unchecked exception.

```java
try {
  Bookland.parse("0-8044-2957-3");
} catch (InvalidCheckDigitException e) {
  e.given();      // "0804429573"
  e.corrected();  // "080442957X"
  e.isbn13();     // "9780804429573"
}

Bookland.parse("979-0-0065-0001-7");  // throws UnassignedIsbnException
Bookland.parse("foucault");           // throws InvalidIsbnException
```

### Custom Range Snapshots

`Ranges.defaultRanges()` loads the embedded `ranges.json` once, on first use. Load a custom snapshot from a JSON string or file without mutating the default:

```java
Ranges ranges = Ranges.fromFile(Path.of("/path/to/ranges.json"));
ranges.serial();
ranges.date();
ranges.groups(); // [Group[prefix=978, group=0, name=English language], ...]
ranges.valid("9780141439518");
ranges.parse("0141439513");
ranges.hyphenate("9780141439518");
ranges.decode("9780141439518");
```

A `Ranges` value has the same `valid`, `valid10`, `valid13`, `parse`, `to13`, `to10`, `hyphenate`, and `decode` as `Bookland`, using its own table.

`Ranges.fromJson` throws `BooklandException` for an invalid payload, and `Ranges.fromFile` also throws `IOException` when the file cannot be read.

## License

[MIT](https://github.com/lineofflight/bookland/blob/main/LICENSE)
