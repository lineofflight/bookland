using System;
using System.Collections.Frozen;
using System.Collections.Generic;
using System.Text;

namespace Bookland;

/// <summary>
/// An immutable, decoded ISBN, normalized to its canonical 13-digit ISBN-13, plus static helpers for
/// cleaning, check digits, validation, parsing, conversion, hyphenation, and language inference.
/// </summary>
public sealed record Isbn
{
    private static readonly FrozenDictionary<string, string> LanguagePrefixes = new Dictionary<string, string>
    {
        ["97887"] = "da",
        ["9783"] = "de",
        ["978960"] = "el",
        ["978618"] = "el",
        ["9780"] = "en",
        ["9781"] = "en",
        ["9798"] = "en",
        ["97884"] = "es",
        ["978950"] = "es",
        ["978956"] = "es",
        ["978958"] = "es",
        ["978959"] = "es",
        ["978968"] = "es",
        ["978970"] = "es",
        ["978987"] = "es",
        ["978607"] = "es",
        ["978951"] = "fi",
        ["978952"] = "fi",
        ["9782"] = "fr",
        ["97910"] = "fr",
        ["978963"] = "hu",
        ["978615"] = "hu",
        ["97888"] = "it",
        ["97912"] = "it",
        ["9784"] = "ja",
        ["97889"] = "ko",
        ["97911"] = "ko",
        ["97890"] = "nl",
        ["97894"] = "nl",
        ["97882"] = "no",
        ["97883"] = "pl",
        ["97885"] = "pt",
        ["97865"] = "pt",
        ["978972"] = "pt",
        ["978989"] = "pt",
        ["978973"] = "ro",
        ["978606"] = "ro",
        ["97891"] = "sv",
        ["978975"] = "tr",
        ["978605"] = "tr",
        ["978625"] = "tr",
        ["9787"] = "zh",
        ["978957"] = "zh",
        ["978986"] = "zh",
    }.ToFrozenDictionary(StringComparer.Ordinal);

    internal Isbn(string isbn13, string? group, string? groupName, string? registrant, string? publication)
    {
        Isbn13 = isbn13;
        Prefix = isbn13.Substring(0, 3);
        Group = group;
        GroupName = groupName;
        Registrant = registrant;
        Publication = publication;
        CheckDigit = isbn13.Substring(12, 1);
    }

    /// <summary>The canonical 13-digit ISBN-13, such as <c>9780141439518</c>.</summary>
    public string Isbn13 { get; }

    /// <summary>The 10-character ISBN-10, or <c>null</c> for <c>979</c> ISBNs.</summary>
    public string? Isbn10 => To10();

    /// <summary>The hyphenated ISBN-13, or the plain ISBN-13 when its group or registrant is unassigned.</summary>
    public string Hyphenated => Format(hyphenated: true);

    /// <summary>The GS1 prefix: <c>978</c> or <c>979</c>.</summary>
    public string Prefix { get; }

    /// <summary>The registration group, such as <c>0</c> or <c>627</c>, or <c>null</c> when unassigned.</summary>
    public string? Group { get; }

    /// <summary>The registration group's Agency name, such as <c>English language</c>, or <c>null</c> when unassigned.</summary>
    public string? GroupName { get; }

    /// <summary>The registrant element, such as <c>14</c>, or <c>null</c> when unassigned.</summary>
    public string? Registrant { get; }

    /// <summary>The publication element, such as <c>143951</c>, or <c>null</c> when the registrant is unassigned.</summary>
    public string? Publication { get; }

    /// <summary>The ISBN-13 check digit (13th character).</summary>
    public string CheckDigit { get; }

    /// <summary>Whether both group and registrant ranges match, leaving at least one publication digit.</summary>
    public bool Assigned => Publication is not null;

    /// <summary>The ISO 639-1 code of a single-language registration group, or <c>null</c>.</summary>
    public string? Language => LanguageOf(Isbn13);

    /// <summary>Returns the canonical ISBN-13.</summary>
    /// <returns>The canonical 13-digit ISBN-13.</returns>
    public override string ToString() => Isbn13;

    /// <summary>Formats the ISBN-13, optionally hyphenated.</summary>
    /// <param name="hyphenated">Whether to hyphenate; ignored when the ISBN is unassigned.</param>
    /// <returns>The formatted ISBN-13.</returns>
    public string Format(bool hyphenated = false)
    {
        if (!hyphenated || !Assigned)
        {
            return Isbn13;
        }

        return $"{Prefix}-{Group}-{Registrant}-{Publication}-{CheckDigit}";
    }

    /// <summary>Converts to ISBN-10, optionally hyphenated.</summary>
    /// <param name="hyphenated">Whether to hyphenate; ignored when the ISBN is unassigned.</param>
    /// <returns>The ISBN-10, or <c>null</c> for <c>979</c> ISBNs.</returns>
    public string? To10(bool hyphenated = false)
    {
        if (Prefix != "978")
        {
            return null;
        }

        var first9 = Isbn13.Substring(3, 9);
        var checkDigit = CheckDigit10(first9);
        if (!hyphenated || !Assigned)
        {
            return first9 + checkDigit;
        }

        return $"{Group}-{Registrant}-{Publication}-{checkDigit}";
    }

    /// <summary>
    /// Strips a leading <c>ISBN</c>, <c>ISBN-10</c>, or <c>ISBN-13</c> label, removes spaces, tabs, no-break spaces,
    /// and ASCII or Unicode hyphens, and uppercases <c>x</c>. Other characters are left untouched.
    /// </summary>
    /// <param name="input">The input to clean.</param>
    /// <returns>The cleaned string.</returns>
    public static string Clean(string input)
    {
        ArgumentNullException.ThrowIfNull(input);

        var start = LabelLength(input);
        var builder = new StringBuilder(input.Length - start);
        for (var i = start; i < input.Length; i++)
        {
            var c = input[i];
            switch (c)
            {
                case '-' or ' ' or '\t' or '\u00a0' or (>= '\u2010' and <= '\u2015') or '\u2212':
                    break;
                case 'x':
                    builder.Append('X');
                    break;
                default:
                    builder.Append(c);
                    break;
            }
        }

        return builder.ToString();
    }

    /// <summary>Computes the ISBN-10 check character for exactly 9 ASCII digits.</summary>
    /// <param name="first9">The first 9 digits.</param>
    /// <returns><c>"0"</c> to <c>"9"</c> or <c>"X"</c>, or <c>null</c> for any other input.</returns>
    public static string? CheckDigit10(string? first9)
    {
        if (first9 is null || first9.Length != 9 || !AllDigits(first9, 0, 9))
        {
            return null;
        }

        var sum = 0;
        for (var i = 0; i < 9; i++)
        {
            sum += (first9[i] - '0') * (10 - i);
        }

        var check = (11 - (sum % 11)) % 11;
        return check == 10 ? "X" : DigitString(check);
    }

    /// <summary>Computes the ISBN-13 check digit for exactly 12 ASCII digits.</summary>
    /// <param name="first12">The first 12 digits.</param>
    /// <returns><c>"0"</c> to <c>"9"</c>, or <c>null</c> for any other input.</returns>
    public static string? CheckDigit13(string? first12)
    {
        if (first12 is null || first12.Length != 12 || !AllDigits(first12, 0, 12))
        {
            return null;
        }

        var sum = 0;
        for (var i = 0; i < 12; i++)
        {
            var digit = first12[i] - '0';
            sum += i % 2 == 1 ? digit * 3 : digit;
        }

        return DigitString((10 - (sum % 10)) % 10);
    }

    /// <summary>Reports whether the cleaned input is a valid ISBN-10.</summary>
    /// <param name="input">The input to check.</param>
    /// <returns><c>true</c> when valid.</returns>
    public static bool Valid10(string? input)
    {
        if (input is null)
        {
            return false;
        }

        var cleaned = Clean(input);
        return IsIsbn10Shaped(cleaned) && CheckDigit10(cleaned.Substring(0, 9))![0] == cleaned[9];
    }

    /// <summary>Reports whether the cleaned input is a valid <c>978</c> or <c>979</c> ISBN-13.</summary>
    /// <param name="input">The input to check.</param>
    /// <returns><c>true</c> when valid.</returns>
    public static bool Valid13(string? input)
    {
        if (input is null)
        {
            return false;
        }

        var cleaned = Clean(input);
        return IsIsbn13Shaped(cleaned) && CheckDigit13(cleaned.Substring(0, 12))![0] == cleaned[12];
    }

    /// <summary>Reports whether the cleaned input is a valid ISBN-10 or ISBN-13.</summary>
    /// <param name="input">The input to check.</param>
    /// <returns><c>true</c> when valid.</returns>
    public static bool Valid(string? input) => Valid10(input) || Valid13(input);

    /// <summary>Parses an ISBN-10 or ISBN-13 into a canonical, decoded <see cref="Isbn"/>.</summary>
    /// <param name="input">The input to parse.</param>
    /// <param name="ranges">The range table to decode against; defaults to <see cref="Ranges.Default"/>.</param>
    /// <returns>The decoded ISBN.</returns>
    /// <exception cref="InvalidIsbnException">The input is not shaped like an ISBN.</exception>
    /// <exception cref="InvalidCheckDigitException">The input is shaped like an ISBN but its check digit is wrong.</exception>
    public static Isbn Parse(string input, Ranges? ranges = null)
    {
        ArgumentNullException.ThrowIfNull(input);
        ranges ??= Ranges.Default;

        var cleaned = Clean(input);
        if (IsIsbn13Shaped(cleaned))
        {
            var first12 = cleaned.Substring(0, 12);
            var expected = CheckDigit13(first12)!;
            if (cleaned[12] != expected[0])
            {
                var corrected = first12 + expected;
                throw new InvalidCheckDigitException(cleaned, corrected, corrected);
            }

            return ranges.DecodeCanonical(cleaned);
        }

        if (IsIsbn10Shaped(cleaned))
        {
            var first9 = cleaned.Substring(0, 9);
            var expected = CheckDigit10(first9)!;
            var isbn13 = Isbn10To13(first9);
            if (cleaned[9] != expected[0])
            {
                throw new InvalidCheckDigitException(cleaned, first9 + expected, isbn13);
            }

            return ranges.DecodeCanonical(isbn13);
        }

        throw new InvalidIsbnException($"Invalid ISBN: \"{input}\"");
    }

    /// <summary>Converts a valid ISBN-10 or ISBN-13 to its 13-digit ISBN-13.</summary>
    /// <param name="input">The input to convert.</param>
    /// <returns>The ISBN-13, or <c>null</c> for invalid input.</returns>
    public static string? To13(string? input) => Canonical13(input);

    /// <summary>Converts a valid ISBN-10 or <c>978</c> ISBN-13 to its 10-character ISBN-10.</summary>
    /// <param name="input">The input to convert.</param>
    /// <returns>The ISBN-10, or <c>null</c> for <c>979</c> ISBNs and invalid input.</returns>
    public static string? To10(string? input)
    {
        var isbn13 = Canonical13(input);
        if (isbn13 is null || !isbn13.StartsWith("978", StringComparison.Ordinal))
        {
            return null;
        }

        var first9 = isbn13.Substring(3, 9);
        return first9 + CheckDigit10(first9);
    }

    /// <summary>
    /// Hyphenates an ISBN-10- or ISBN-13-shaped input using the range table, without checking its check digit.
    /// </summary>
    /// <param name="input">The input to hyphenate.</param>
    /// <param name="ranges">The range table to use; defaults to <see cref="Ranges.Default"/>.</param>
    /// <returns>The hyphenated ISBN, or the cleaned input when unassigned or not ISBN-shaped.</returns>
    public static string Hyphenate(string input, Ranges? ranges = null) => (ranges ?? Ranges.Default).Hyphenate(input);

    /// <summary>Parses and decodes a valid ISBN-10 or ISBN-13.</summary>
    /// <param name="input">The input to decode.</param>
    /// <param name="ranges">The range table to decode against; defaults to <see cref="Ranges.Default"/>.</param>
    /// <returns>The decoded ISBN, or <c>null</c> for invalid input or bad check digits.</returns>
    public static Isbn? Decode(string? input, Ranges? ranges = null) => (ranges ?? Ranges.Default).Decode(input);

    /// <summary>
    /// Infers the ISO 639-1 language code of an ISBN-10- or ISBN-13-shaped input from its single-language
    /// registration group, without checking its check digit.
    /// </summary>
    /// <param name="input">The input to inspect.</param>
    /// <returns>The two-letter language code, or <c>null</c> for multilingual groups and invalid shapes.</returns>
    public static string? LanguageOf(string? input)
    {
        var as13 = input is null ? null : ShapedAs13(Clean(input));
        if (as13 is null)
        {
            return null;
        }

        for (var length = 6; length >= 4; length--)
        {
            if (LanguagePrefixes.TryGetValue(as13.Substring(0, length), out var language))
            {
                return language;
            }
        }

        return null;
    }

    internal static bool IsIsbn10Shaped(string cleaned) =>
        cleaned.Length == 10 && AllDigits(cleaned, 0, 9) && (IsDigit(cleaned[9]) || cleaned[9] == 'X');

    internal static bool IsIsbn13Shaped(string cleaned) =>
        cleaned.Length == 13 && cleaned[0] == '9' && cleaned[1] == '7' && (cleaned[2] == '8' || cleaned[2] == '9') &&
        AllDigits(cleaned, 3, 13);

    // Returns a cleaned input as an ISBN-13-shaped string (ISBN-10s get a placeholder check digit), or null.
    internal static string? ShapedAs13(string cleaned)
    {
        if (IsIsbn13Shaped(cleaned))
        {
            return cleaned;
        }

        return IsIsbn10Shaped(cleaned) ? "978" + cleaned.Substring(0, 9) + "0" : null;
    }

    internal static string? Canonical13(string? input)
    {
        if (input is null)
        {
            return null;
        }

        var cleaned = Clean(input);
        if (IsIsbn13Shaped(cleaned))
        {
            return CheckDigit13(cleaned.Substring(0, 12))![0] == cleaned[12] ? cleaned : null;
        }

        if (IsIsbn10Shaped(cleaned))
        {
            var first9 = cleaned.Substring(0, 9);
            return CheckDigit10(first9)![0] == cleaned[9] ? Isbn10To13(first9) : null;
        }

        return null;
    }

    private static string Isbn10To13(string first9)
    {
        var first12 = "978" + first9;
        return first12 + CheckDigit13(first12);
    }

    // Length of a leading (?i)\A[ \t\n\f\r]*isbn(?:-?1[03])?[ \t\n\f\r]*:? label, or 0 when absent.
    private static int LabelLength(string input)
    {
        var i = SkipWhitespace(input, 0);
        if (i + 4 > input.Length || !Ascii.EqualsIgnoreCase(input.AsSpan(i, 4), "isbn"))
        {
            return 0;
        }

        i += 4;
        var j = i < input.Length && input[i] == '-' ? i + 1 : i;
        if (j + 1 < input.Length && input[j] == '1' && (input[j + 1] == '0' || input[j + 1] == '3'))
        {
            i = j + 2;
        }

        i = SkipWhitespace(input, i);
        return i < input.Length && input[i] == ':' ? i + 1 : i;
    }

    private static int SkipWhitespace(string input, int i)
    {
        while (i < input.Length && input[i] is ' ' or '\t' or '\n' or '\f' or '\r')
        {
            i++;
        }

        return i;
    }

    private static bool IsDigit(char c) => c is >= '0' and <= '9';

    private static bool AllDigits(string value, int start, int end)
    {
        for (var i = start; i < end; i++)
        {
            if (!IsDigit(value[i]))
            {
                return false;
            }
        }

        return true;
    }

    private static string DigitString(int digit) => ((char)('0' + digit)).ToString();
}
