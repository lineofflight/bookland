# Bookland .NET Package

- Target: `net8.0`, zero runtime dependencies (`System.Text.Json` from the shared framework only), nullable enabled, warnings as errors, XML docs on every public member.
- Version: `<Version>` in `src/Bookland/Bookland.csproj` uses plain SemVer (`1.0.0`), with patch bumps for range updates.
- Embedded ranges: `src/Bookland/ranges.json` is an `EmbeddedResource` (`Bookland.ranges.json`) that must match root `../ranges.json` byte for byte.
- API: namespace `Bookland`; `Isbn` (immutable record plus static `Clean`, `CheckDigit10`, `CheckDigit13`, `Valid10`, `Valid13`, `Valid`, `Parse`, `To13`, `To10`, `Hyphenate`, `Decode`, `LanguageOf`), `Ranges` (`Default`, `FromJson`, `FromFile`, `Groups`, `Hyphenate`, `Decode`), `RegistrationGroup` (C# forbids a `Group` property on a type named `Group`), and `BooklandException` (`InvalidIsbnException`, `InvalidCheckDigitException`).
- Static language lookup is `Isbn.LanguageOf` because C# forbids a static method and instance property sharing the name `Language`.
- Commands: `dotnet test -c Release` and `dotnet pack src/Bookland/Bookland.csproj -c Release -o nupkg` (or the same via `mcr.microsoft.com/dotnet/sdk:8.0` in Docker).
