# Bookland for .NET

Immutable, offline ISBN-10 and ISBN-13 library for .NET 8 and later, usable from C#, F#, and VB.NET. Bookland embeds a snapshot of the International ISBN Agency range table for offline validation, hyphenation, and structural decoding, with an explicit JSON loader when you want to supply a newer snapshot without mutating global state.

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

`Isbn` is an immutable `sealed record`. Both ISBN-10 and ISBN-13 inputs normalize to canonical 13-digit ISBN-13 values on parse (`Isbn10` and `To10` return `null` for `979` prefixes). Only a number in an assigned range parses, so `Assigned` is always `true`.

### Validation and Helpers

```csharp
Isbn.Valid("0-8044-2957-x");             // true
Isbn.Valid10("0-8044-2957-x");           // true
Isbn.Valid13("9798886451740");           // true
Isbn.Valid("979-0-0065-0001-7");         // false (an ISMN, outside the ISBN ranges)
Isbn.ValidCheckDigit("9790006500017");   // true (shape and check digit only)
Isbn.Clean("ISBN-10: 0-8044-2957-x");    // "080442957X"
Isbn.CheckDigit10("080442957");          // "X"
Isbn.CheckDigit13("978014143951");       // "8"
Isbn.To13("0141439513");                 // "9780141439518"
Isbn.To10("978-0-8044-2957-3");          // "080442957X"
Isbn.Hyphenate("0141439513");            // "0-14-143951-3"
Isbn.Decode("0141439510");               // null (bad check digit)
Isbn.LanguageOf("979-10-375-0000-7");    // "fr"
```

A number is valid only when it has the right check digit and falls in a range the International ISBN Agency has assigned. Unassigned numbers, such as `979-0` ISMNs for printed music, are not ISBNs. Validity therefore depends on the range snapshot: a number in a newly assigned range is invalid until you update the package or load a fresher `ranges.json`. `Isbn.ValidCheckDigit` checks shape and check digit alone.

`Isbn.To13`, `Isbn.To10`, and `Isbn.Decode` return `null` for anything `Isbn.Valid` rejects.

### Errors

Bad check digits are never silently repaired. `Isbn.Parse` throws `InvalidIsbnException` when the input is not shaped like an ISBN, `UnassignedIsbnException` when it is outside the assigned ranges, and `InvalidCheckDigitException` with `Given`, `Corrected`, and canonical `Isbn13` properties when it is in an assigned range with the wrong check digit. A correction is therefore always a real ISBN. All three derive from `BooklandException`.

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

try
{
    Isbn.Parse("979-0-0065-0001-7");
}
catch (UnassignedIsbnException e)
{
    e.Message;   // "Unassigned ISBN: \"979-0-0065-0001-7\""
}
```

### Custom Range Snapshots

`Ranges.Default` is loaded lazily from the embedded `ranges.json` snapshot and is safe to share across threads. Load a custom snapshot from a JSON string or file without mutating `Ranges.Default`:

```csharp
var ranges = Ranges.FromFile("/path/to/ranges.json");
ranges.Serial;
ranges.Date;
ranges.Groups();                      // RegistrationGroup { Prefix = 978, Group = 0, Name = English language }, ...
ranges.Valid("9780141439518");        // also Valid10, Valid13
ranges.Parse("9780141439518");        // Isbn, or throws as Isbn.Parse does
ranges.To13("0141439513");            // also To10
ranges.Hyphenate("9780141439518");
ranges.Decode("9780141439518");       // Isbn or null
```

The static `Isbn.Valid`, `Valid10`, `Valid13`, `Parse`, `To13`, `To10`, `Hyphenate`, and `Decode` also take the table as an optional second argument:

```csharp
Isbn.Valid("9780141439518", ranges);
Isbn.Parse("9780141439518", ranges);
```

## License

[MIT](https://github.com/lineofflight/bookland/blob/main/LICENSE)
