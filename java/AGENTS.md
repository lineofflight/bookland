# Bookland Java Library

- Target: Java 17+ (`maven.compiler.release` 17), zero runtime dependencies (JUnit 5 is test-scoped only), `-Xlint:all -Werror`, immutable types.
- Coordinates: `io.github.lineofflight:bookland` in `pom.xml`, plain SemVer, with patch bumps for range updates.
- Embedded ranges: `src/main/resources/io/github/lineofflight/bookland/ranges.json` must match root `../ranges.json` byte for byte.
- API: `Bookland` (`clean`, `checkDigit10`, `checkDigit13`, `valid10`, `valid13`, `valid`, `parse`, `to13`, `to10`, `hyphenate`, `decode`, `language`), `Ranges` (`defaultRanges`, `fromJson`, `fromFile`, `source`, `serial`, `date`, `groups`, `hyphenate`, `decode`), the `Isbn` and `Group` records, and `BooklandException`, `InvalidIsbnException`, and `InvalidCheckDigitException`.
- Commands: `mvn -B verify` (tests, javadoc, sources jar). Releases run `mvn -B deploy -Prelease`, which signs with GPG and publishes to Maven Central.
