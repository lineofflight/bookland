# Bookland for .NET

Immutable, offline ISBN-10 and ISBN-13 library for .NET 8 and later, usable from C#, F#, and VB.NET. Bookland embeds a snapshot of the International ISBN Agency range table for offline hyphenation and structural decoding, with an explicit JSON loader when you want to supply a newer snapshot without mutating global state.

For live book metadata, edition records, and library catalogue lookups, see [isbn.io](https://isbn.io).

## Installation

```bash
dotnet add package Bookland
```

## Usage

```csharp
using Bookland;

var isbn = Isbn.Parse("ISBN 978-0-14-143951-8");
isbn.Isbn13;                      // "9780141439518"
isbn.ToString();                  // "9780141439518"
isbn.Format(hyphenated: true);    // "978-0-14-143951-8"
isbn.Hyphenated;                  // "978-0-14-143951-8"
isbn.Isbn10;                      // "0141439513"
isbn.To10(hyphenated: true);      // "0-14-143951-3"
isbn.Prefix;                      // "978"
isbn.Group;                       // "0"
isbn.GroupName;                   // "English language"
isbn.Registrant;                  // "14"
isbn.Publication;                 // "143951"
isbn.CheckDigit;                  // "8"
isbn.Assigned;                    // true
isbn.Language;                    // "en"
```

`Isbn` is an immutable `sealed record`. Both ISBN-10 and ISBN-13 inputs normalize to canonical 13-digit ISBN-13 values on parse (`Isbn10` and `To10` return `null` for `979` prefixes).

### Validation and Helpers

```csharp
Isbn.Valid("0-8044-2957-x");             // true
Isbn.Valid10("0-8044-2957-x");           // true
Isbn.Valid13("9798886451740");           // true
Isbn.Clean("ISBN-10: 0-8044-2957-x");    // "080442957X"
Isbn.CheckDigit10("080442957");          // "X"
Isbn.CheckDigit13("978014143951");       // "8"
Isbn.To13("0141439513");                 // "9780141439518"
Isbn.To10("978-0-8044-2957-3");          // "080442957X"
Isbn.Hyphenate("0141439513");            // "0-14-143951-3"
Isbn.Decode("0141439510");               // null (bad check digit)
Isbn.LanguageOf("979-10-375-0000-7");    // "fr"
```

### Errors

Bad check digits are never silently repaired. `Isbn.Parse` throws `InvalidCheckDigitException` with `Given`, `Corrected`, and canonical `Isbn13` properties, or `InvalidIsbnException` when the input is not shaped like an ISBN. Both derive from `BooklandException`.

```csharp
try
{
    Isbn.Parse("0-8044-2957-3");
}
catch (InvalidCheckDigitException e)
{
    e.Given;     // "0804429573"
    e.Corrected; // "080442957X"
    e.Isbn13;    // "9780804429573"
}
```

### Custom Range Snapshots

`Ranges.Default` is loaded lazily from the embedded `ranges.json` snapshot and is safe to share across threads. Load a custom snapshot from a JSON string or file without mutating `Ranges.Default`:

```csharp
var ranges = Ranges.FromFile("/path/to/ranges.json");
ranges.Serial;
ranges.Date;
ranges.Groups();                      // RegistrationGroup { Prefix = 978, Group = 0, Name = English language }, ...
ranges.Hyphenate("9780141439518");
ranges.Decode("9780141439518");       // Isbn or null
Isbn.Parse("9780141439518", ranges);
```

## License

[MIT](https://github.com/lineofflight/bookland/blob/main/LICENSE)
