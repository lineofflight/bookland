using System;
using System.Collections.Frozen;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.Json;

namespace Bookland;

/// <summary>
/// An immutable International ISBN Agency range table used for validation, parsing, hyphenation, and decoding.
/// </summary>
public sealed class Ranges
{
    private static readonly Lazy<Ranges> DefaultRanges = new(LoadDefault);

    private static readonly int[] PowersOf10 = [1, 10, 100, 1_000, 10_000, 100_000, 1_000_000, 10_000_000];

    private readonly FrozenDictionary<string, Rule[]> _prefixes;
    private readonly FrozenDictionary<string, Entry> _groups;

    private Ranges(string source, string serial, string date, FrozenDictionary<string, Rule[]> prefixes, FrozenDictionary<string, Entry> groups)
    {
        Source = source;
        Serial = serial;
        Date = date;
        _prefixes = prefixes;
        _groups = groups;
    }

    /// <summary>The range table embedded in this package, loaded lazily and shared across threads.</summary>
    public static Ranges Default => DefaultRanges.Value;

    /// <summary>The URL the snapshot was fetched from, or an empty string.</summary>
    public string Source { get; }

    /// <summary>The Agency's message serial number, or an empty string.</summary>
    public string Serial { get; }

    /// <summary>The Agency's message date, or an empty string.</summary>
    public string Date { get; }

    /// <summary>Parses a <c>ranges.json</c> payload into a new range table. Never mutates <see cref="Default"/>.</summary>
    /// <param name="json">The JSON payload.</param>
    /// <returns>The range table.</returns>
    /// <exception cref="ArgumentException">The payload is not valid <c>ranges.json</c>.</exception>
    public static Ranges FromJson(string json)
    {
        ArgumentNullException.ThrowIfNull(json);

        JsonDocument document;
        try
        {
            document = JsonDocument.Parse(json);
        }
        catch (JsonException e)
        {
            throw new ArgumentException($"Invalid ranges JSON: {e.Message}", nameof(json), e);
        }

        using (document)
        {
            var root = document.RootElement;
            if (root.ValueKind != JsonValueKind.Object)
            {
                throw new ArgumentException("Ranges JSON root must be an object", nameof(json));
            }

            if (!root.TryGetProperty("prefixes", out var rawPrefixes) || !IsNonEmptyObject(rawPrefixes) ||
                !root.TryGetProperty("groups", out var rawGroups) || !IsNonEmptyObject(rawGroups))
            {
                throw new ArgumentException("Ranges JSON must contain non-empty prefixes and groups objects", nameof(json));
            }

            var prefixes = new Dictionary<string, Rule[]>(StringComparer.Ordinal);
            foreach (var property in rawPrefixes.EnumerateObject())
            {
                RequireKey(property.Name, "prefix");
                prefixes[property.Name] = ParseRules(property.Value, property.Name);
            }

            var groups = new Dictionary<string, Entry>(StringComparer.Ordinal);
            foreach (var property in rawGroups.EnumerateObject())
            {
                RequireKey(property.Name, "group");
                var entry = property.Value;
                if (entry.ValueKind != JsonValueKind.Object)
                {
                    throw new ArgumentException($"Group {property.Name} must be an object", nameof(json));
                }

                if (!entry.TryGetProperty("name", out var name) || name.ValueKind != JsonValueKind.String)
                {
                    throw new ArgumentException($"Group {property.Name} name must be a string", nameof(json));
                }

                var rules = entry.TryGetProperty("ranges", out var rawRules) && rawRules.ValueKind != JsonValueKind.Null
                    ? ParseRules(rawRules, property.Name)
                    : [];
                groups[property.Name] = new Entry(name.GetString()!, rules);
            }

            return new Ranges(
                StringField(root, "source"),
                StringField(root, "serial"),
                StringField(root, "date"),
                prefixes.ToFrozenDictionary(StringComparer.Ordinal),
                groups.ToFrozenDictionary(StringComparer.Ordinal));
        }
    }

    /// <summary>Reads a UTF-8 <c>ranges.json</c> file into a new range table. Never mutates <see cref="Default"/>.</summary>
    /// <param name="path">The file path.</param>
    /// <returns>The range table.</returns>
    /// <exception cref="ArgumentException">The file is not valid <c>ranges.json</c>.</exception>
    public static Ranges FromFile(string path) => FromJson(File.ReadAllText(path, Encoding.UTF8));

    /// <summary>
    /// Lists the registration groups in this table, sorted by prefix and then by group as strings,
    /// so <c>979-10</c> comes before <c>979-8</c>.
    /// </summary>
    /// <returns>The registration groups.</returns>
    public IReadOnlyList<RegistrationGroup> Groups() =>
        Array.AsReadOnly(_groups
            .OrderBy(pair => pair.Key, StringComparer.Ordinal)
            .Select(pair =>
            {
                var parts = pair.Key.Split('-', 2);
                return new RegistrationGroup(parts[0], parts.Length > 1 ? parts[1] : string.Empty, pair.Value.Name);
            })
            .ToArray());

    /// <summary>
    /// Hyphenates an ISBN-10- or ISBN-13-shaped input using this table, without checking its check digit.
    /// </summary>
    /// <param name="input">The input to hyphenate.</param>
    /// <returns>The hyphenated ISBN, or the cleaned input when unassigned or not ISBN-shaped.</returns>
    public string Hyphenate(string input)
    {
        var cleaned = Isbn.Clean(input);
        var as13 = Isbn.ShapedAs13(cleaned);
        if (as13 is null)
        {
            return cleaned;
        }

        var (group, _, registrant, publication) = SplitParts(as13);
        if (publication is null)
        {
            return cleaned;
        }

        return cleaned.Length == 10
            ? $"{group}-{registrant}-{publication}-{cleaned[9]}"
            : $"{as13.Substring(0, 3)}-{group}-{registrant}-{publication}-{cleaned[12]}";
    }

    /// <summary>
    /// Reports whether the cleaned input is a valid ISBN-10: one with the right check digit, in a range this
    /// table lists as assigned.
    /// </summary>
    /// <param name="input">The input to check.</param>
    /// <returns><c>true</c> when valid.</returns>
    public bool Valid10(string? input) =>
        input is not null && Isbn.Clean(input) is { Length: 10 } cleaned && DecodeCleaned(cleaned) is not null;

    /// <summary>
    /// Reports whether the cleaned input is a valid <c>978</c> or <c>979</c> ISBN-13: one with the right check
    /// digit, in a range this table lists as assigned.
    /// </summary>
    /// <param name="input">The input to check.</param>
    /// <returns><c>true</c> when valid.</returns>
    public bool Valid13(string? input) =>
        input is not null && Isbn.Clean(input) is { Length: 13 } cleaned && DecodeCleaned(cleaned) is not null;

    /// <summary>
    /// Reports whether the cleaned input is a valid ISBN-10 or ISBN-13: one with the right check digit, in a
    /// range this table lists as assigned.
    /// </summary>
    /// <param name="input">The input to check.</param>
    /// <returns><c>true</c> when valid.</returns>
    public bool Valid(string? input) => Decode(input) is not null;

    /// <summary>Parses an ISBN-10 or ISBN-13 into a canonical, decoded <see cref="Isbn"/> using this table.</summary>
    /// <param name="input">The input to parse.</param>
    /// <returns>The decoded ISBN.</returns>
    /// <exception cref="InvalidIsbnException">The input is not shaped like an ISBN.</exception>
    /// <exception cref="UnassignedIsbnException">The input is outside the ranges this table lists as assigned.</exception>
    /// <exception cref="InvalidCheckDigitException">The input is in an assigned range but its check digit is wrong.</exception>
    public Isbn Parse(string input)
    {
        ArgumentNullException.ThrowIfNull(input);

        var cleaned = Isbn.Clean(input);
        var as13 = Isbn.ShapedAs13(cleaned) ?? throw new InvalidIsbnException($"Invalid ISBN: \"{input}\"");
        var isbn = Corrected(as13) ?? throw new UnassignedIsbnException($"Unassigned ISBN: \"{input}\"");
        var corrected = InFormOf(cleaned, isbn);
        if (cleaned != corrected)
        {
            throw new InvalidCheckDigitException(cleaned, corrected, isbn.Isbn13);
        }

        return isbn;
    }

    /// <summary>Converts a valid ISBN-10 or ISBN-13 to its 13-digit ISBN-13 using this table.</summary>
    /// <param name="input">The input to convert.</param>
    /// <returns>The ISBN-13, or <c>null</c> for invalid input.</returns>
    public string? To13(string? input) => Decode(input)?.Isbn13;

    /// <summary>Converts a valid ISBN-10 or <c>978</c> ISBN-13 to its 10-character ISBN-10 using this table.</summary>
    /// <param name="input">The input to convert.</param>
    /// <returns>The ISBN-10, or <c>null</c> for <c>979</c> ISBNs and invalid input.</returns>
    public string? To10(string? input) => Decode(input)?.Isbn10;

    /// <summary>Parses and decodes a valid ISBN-10 or ISBN-13 using this table.</summary>
    /// <param name="input">The input to decode.</param>
    /// <returns>The decoded ISBN, or <c>null</c> for invalid shapes, unassigned ranges, or bad check digits.</returns>
    public Isbn? Decode(string? input) => input is null ? null : DecodeCleaned(Isbn.Clean(input));

    private static string InFormOf(string cleaned, Isbn isbn) => cleaned.Length == 13 ? isbn.Isbn13 : isbn.Isbn10!;

    private Isbn? DecodeCleaned(string cleaned)
    {
        var as13 = Isbn.ShapedAs13(cleaned);
        var isbn = as13 is null ? null : Corrected(as13);
        return isbn is not null && cleaned == InFormOf(cleaned, isbn) ? isbn : null;
    }

    // Decodes the ISBN that an ISBN-13-shaped string is once its check digit is right, or null when unassigned.
    private Isbn? Corrected(string as13)
    {
        var first12 = as13.Substring(0, 12);
        var isbn13 = first12 + Isbn.CheckDigit13(first12);
        return SplitParts(isbn13) is ({ } group, { } groupName, { } registrant, { } publication)
            ? new Isbn(isbn13, group, groupName, registrant, publication)
            : null;
    }

    private static Ranges LoadDefault()
    {
        using var stream = typeof(Ranges).Assembly.GetManifestResourceStream("Bookland.ranges.json")
            ?? throw new InvalidOperationException("Embedded ranges.json not found");
        using var reader = new StreamReader(stream, Encoding.UTF8);
        return FromJson(reader.ReadToEnd());
    }

    private static bool IsNonEmptyObject(JsonElement element) =>
        element.ValueKind == JsonValueKind.Object && element.EnumerateObject().MoveNext();

    private static void RequireKey(string key, string kind)
    {
        if (key.Length == 0)
        {
            throw new ArgumentException($"Ranges JSON {kind} key must be non-empty", "json");
        }
    }

    private static string StringField(JsonElement root, string field)
    {
        if (!root.TryGetProperty(field, out var value) || value.ValueKind == JsonValueKind.Null)
        {
            return string.Empty;
        }

        if (value.ValueKind != JsonValueKind.String)
        {
            throw new ArgumentException($"Ranges JSON {field} must be a string", "json");
        }

        return value.GetString()!;
    }

    private static Rule[] ParseRules(JsonElement rawRules, string context)
    {
        if (rawRules.ValueKind != JsonValueKind.Array)
        {
            throw new ArgumentException($"Ranges for {context} must be an array", "json");
        }

        var rules = new List<Rule>(rawRules.GetArrayLength());
        foreach (var triple in rawRules.EnumerateArray())
        {
            if (triple.ValueKind != JsonValueKind.Array || triple.GetArrayLength() != 3 ||
                !triple[0].TryGetInt32(out var low) || !triple[1].TryGetInt32(out var high) ||
                !triple[2].TryGetInt32(out var length))
            {
                throw new ArgumentException($"Invalid rule {triple.GetRawText()} in {context}", "json");
            }

            if (low < 0 || high < low || high > 9_999_999 || length < 1 || length > 7)
            {
                throw new ArgumentException($"Out-of-bounds rule {triple.GetRawText()} in {context}", "json");
            }

            rules.Add(new Rule(low, high, length));
        }

        return rules.ToArray();
    }

    private static string? MatchPart(Rule[]? rules, string digits)
    {
        if (rules is null || rules.Length == 0 || digits.Length == 0)
        {
            return null;
        }

        var seven = digits.Length > 7 ? digits.Substring(0, 7) : digits;
        var value = int.Parse(seven, System.Globalization.CultureInfo.InvariantCulture) * PowersOf10[7 - seven.Length];

        foreach (var rule in rules)
        {
            if (value < rule.Low || value > rule.High)
            {
                continue;
            }

            return rule.Length > digits.Length ? null : digits.Substring(0, rule.Length);
        }

        return null;
    }

    private (string? Group, string? GroupName, string? Registrant, string? Publication) SplitParts(string isbn13)
    {
        var prefix = isbn13.Substring(0, 3);
        var group = MatchPart(_prefixes.GetValueOrDefault(prefix), isbn13.Substring(3, 9));
        if (group is null || !_groups.TryGetValue($"{prefix}-{group}", out var entry))
        {
            return (null, null, null, null);
        }

        var rest = isbn13.Substring(3 + group.Length, 9 - group.Length);
        var registrant = MatchPart(entry.Rules, rest);
        if (registrant is null || registrant.Length >= rest.Length)
        {
            return (group, entry.Name, null, null);
        }

        return (group, entry.Name, registrant, rest.Substring(registrant.Length));
    }

    private readonly record struct Rule(int Low, int High, int Length);

    private sealed record Entry(string Name, Rule[] Rules);
}
