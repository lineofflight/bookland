using System.Reflection;
using Xunit;

namespace Bookland.Tests;

internal static class Repo
{
    private static readonly string Root = FindRoot();

    public static string Path(params string[] parts) => System.IO.Path.Combine([Root, .. parts]);

    private static string FindRoot()
    {
        for (var dir = new DirectoryInfo(AppContext.BaseDirectory); dir is not null; dir = dir.Parent)
        {
            if (File.Exists(System.IO.Path.Combine(dir.FullName, "ranges.json")) &&
                File.Exists(System.IO.Path.Combine(dir.FullName, "spec", "tests.json")))
            {
                return dir.FullName;
            }
        }

        throw new InvalidOperationException("Repository root not found");
    }
}

public class BooklandTests
{
    private const string CustomJson = """
        {
          "source": "test",
          "serial": "custom-serial",
          "date": "today",
          "prefixes": {"978": [[0, 5999999, 1]]},
          "groups": {"978-0": {"name": "Custom group", "ranges": [[0, 9999999, 3]]}}
        }
        """;

    [Fact]
    public void ParsesIntoDecodedValue()
    {
        var isbn = Isbn.Parse("ISBN 978-0-14-143951-8");

        Assert.Equal("9780141439518", isbn.Isbn13);
        Assert.Equal("9780141439518", isbn.ToString());
        Assert.Equal("9780141439518", isbn.Format());
        Assert.Equal("978-0-14-143951-8", isbn.Format(hyphenated: true));
        Assert.Equal("0141439513", isbn.To10());
        Assert.Equal("0-14-143951-3", isbn.To10(hyphenated: true));
        Assert.Equal("978", isbn.Prefix);
        Assert.Equal("0", isbn.Group);
        Assert.Equal("English language", isbn.GroupName);
        Assert.Equal("14", isbn.Registrant);
        Assert.Equal("143951", isbn.Publication);
        Assert.Equal("8", isbn.CheckDigit);
        Assert.True(isbn.Assigned);
        Assert.Equal("en", isbn.Language);
    }

    [Fact]
    public void UnassignedIsNotAnIsbn()
    {
        var e = Assert.Throws<UnassignedIsbnException>(() => Isbn.Parse("9786270000001"));

        Assert.Equal("Unassigned ISBN: \"9786270000001\"", e.Message);
        Assert.IsNotAssignableFrom<InvalidIsbnException>(e);
        Assert.Null(Isbn.Decode("9786270000001"));
        Assert.Equal("9786270000001", Isbn.Hyphenate("9786270000001"));
    }

    [Fact]
    public void To10IsNullFor979()
    {
        var isbn = Isbn.Parse("979-10-375-0000-7");

        Assert.Null(isbn.Isbn10);
        Assert.Null(isbn.To10(hyphenated: true));
    }

    [Fact]
    public void ExceptionsShareBaseType()
    {
        Assert.IsAssignableFrom<BooklandException>(Assert.ThrowsAny<Exception>(() => Isbn.Parse("foucault")));
        Assert.IsAssignableFrom<BooklandException>(Assert.ThrowsAny<Exception>(() => Isbn.Parse("0141439510")));
        Assert.IsAssignableFrom<BooklandException>(Assert.ThrowsAny<Exception>(() => Isbn.Parse("9790006500017")));
    }

    [Fact]
    public void NullInputs()
    {
        Assert.Throws<ArgumentNullException>(() => Isbn.Clean(null!));
        Assert.Throws<ArgumentNullException>(() => Isbn.Parse(null!));
        Assert.Throws<ArgumentNullException>(() => Isbn.Hyphenate(null!));
        Assert.Throws<ArgumentNullException>(() => Ranges.Default.Parse(null!));
        Assert.False(Isbn.ValidCheckDigit(null));
        Assert.False(Isbn.Valid(null));
        Assert.False(Isbn.Valid10(null));
        Assert.False(Isbn.Valid13(null));
        Assert.Null(Isbn.CheckDigit10(null));
        Assert.Null(Isbn.CheckDigit13(null));
        Assert.Null(Isbn.To13(null));
        Assert.Null(Isbn.To10(null));
        Assert.Null(Isbn.Decode(null));
        Assert.Null(Isbn.LanguageOf(null));
    }

    [Fact]
    public void CleanOnlyStripsAsciiLabel()
    {
        Assert.Equal("\u0131SBN9780141439518", Isbn.Clean("\u0131SBN 978-0-14-143951-8"));
        Assert.Equal("0141439513", Isbn.Clean("\n\r\fISBN\n:0141439513"));
    }

    [Fact]
    public void HyphenateDoesNotRecleanLabels()
    {
        Assert.Equal("ISBN9780141439518", Isbn.Hyphenate("ISBN ISBN 9780141439518"));
    }

    [Fact]
    public void ValuesAreEqualByContent()
    {
        Assert.Equal(Isbn.Parse("0141439513"), Isbn.Parse("978-0-14-143951-8"));
        Assert.Equal(Isbn.Parse("0141439513").GetHashCode(), Isbn.Parse("9780141439518").GetHashCode());
    }

    [Fact]
    public void IsbnHasNoPublicSettersOrConstructors()
    {
        var type = typeof(Isbn);

        Assert.True(type.IsSealed);
        Assert.Empty(type.GetConstructors(BindingFlags.Public | BindingFlags.Instance));
        Assert.All(type.GetProperties(BindingFlags.Public | BindingFlags.Instance), p => Assert.Null(p.SetMethod));
    }

    [Fact]
    public void RangesHasNoPublicSettersOrConstructors()
    {
        var type = typeof(Ranges);

        Assert.True(type.IsSealed);
        Assert.Empty(type.GetConstructors(BindingFlags.Public | BindingFlags.Instance));
        Assert.All(type.GetProperties(BindingFlags.Public | BindingFlags.Instance | BindingFlags.Static), p => Assert.Null(p.SetMethod));
        Assert.All(type.GetFields(BindingFlags.NonPublic | BindingFlags.Instance | BindingFlags.Static), f => Assert.True(f.IsInitOnly));
    }

    [Fact]
    public void DefaultIsSingletonWithMetadata()
    {
        Assert.Same(Ranges.Default, Ranges.Default);
        Assert.Equal("https://www.isbn-international.org/export_rangemessage.xml", Ranges.Default.Source);
        Assert.NotEmpty(Ranges.Default.Serial);
        Assert.NotEmpty(Ranges.Default.Date);
    }

    [Fact]
    public void CustomRangesFromJson()
    {
        var ranges = Ranges.FromJson(CustomJson);

        Assert.Equal("test", ranges.Source);
        Assert.Equal("custom-serial", ranges.Serial);
        Assert.Equal("today", ranges.Date);
        Assert.Equal("978-0-141-43951-8", ranges.Hyphenate("9780141439518"));
        Assert.Equal("0-141-43951-3", ranges.Hyphenate("0141439513"));
        Assert.Equal("9783161484100", ranges.Hyphenate("9783161484100"));

        var decoded = ranges.Decode("9780141439518");
        Assert.NotNull(decoded);
        Assert.Equal("Custom group", decoded.GroupName);
        Assert.Equal("141", decoded.Registrant);
        Assert.Null(ranges.Decode("9780141439510"));

        Assert.Equal("Custom group", Isbn.Parse("9780141439518", ranges).GroupName);
        Assert.Equal("978-0-141-43951-8", Isbn.Hyphenate("9780141439518", ranges));
        Assert.Equal("Custom group", Isbn.Decode("9780141439518", ranges)!.GroupName);
    }

    [Fact]
    public void ValidityFollowsRanges()
    {
        var custom = Ranges.FromJson(CustomJson);

        // 978-3 is assigned in the default ranges but absent from the custom groups.
        const string German13 = "9783161484100";
        const string German10 = "316148410X";
        Assert.True(Isbn.Valid(German13));
        Assert.True(Isbn.Valid13(German13));
        Assert.True(Isbn.Valid10(German10));
        Assert.False(custom.Valid(German13));
        Assert.False(custom.Valid(German10));
        Assert.False(custom.Valid13(German13));
        Assert.False(custom.Valid10(German10));
        Assert.False(Isbn.Valid(German13, custom));
        Assert.False(Isbn.Valid13(German13, custom));
        Assert.False(Isbn.Valid10(German10, custom));
        Assert.True(Isbn.ValidCheckDigit(German13));
        Assert.True(Isbn.ValidCheckDigit(German10));
        Assert.Throws<UnassignedIsbnException>(() => custom.Parse(German13));
        Assert.Throws<UnassignedIsbnException>(() => Isbn.Parse(German10, custom));
        Assert.Null(custom.To13(German10));
        Assert.Null(custom.To10(German13));
        Assert.Null(custom.Decode(German13));
        Assert.Null(Isbn.To13(German10, custom));
        Assert.Null(Isbn.To10(German13, custom));
        Assert.Null(Isbn.Decode(German13, custom));

        // 978-0 is assigned in both.
        Assert.Equal("9780141439518", custom.Parse("0141439513").Isbn13);
        Assert.True(custom.Valid("9780141439518"));
        Assert.True(custom.Valid13("9780141439518"));
        Assert.True(custom.Valid10("0141439513"));
        Assert.False(custom.Valid10("9780141439518"));
        Assert.False(custom.Valid13("0141439513"));
        Assert.Equal("9780141439518", custom.To13("0141439513"));
        Assert.Equal("0141439513", custom.To10("9780141439518"));
        Assert.Equal("9780141439518", custom.Parse("9780141439518").Isbn13);
        Assert.Equal("9780141439518", Assert.Throws<InvalidCheckDigitException>(() => custom.Parse("9780141439510")).Corrected);
        Assert.Throws<InvalidIsbnException>(() => custom.Parse("foucault"));

        // A wrong check digit outside the ranges is unassigned: no correction makes it an ISBN.
        Assert.Throws<UnassignedIsbnException>(() => Isbn.Parse("9790006500018"));
        Assert.Throws<UnassignedIsbnException>(() => custom.Parse("9783161484109"));
    }

    [Fact]
    public void GroupsAreListedInOrder()
    {
        Assert.Equal([new RegistrationGroup("978", "0", "Custom group")], Ranges.FromJson(CustomJson).Groups());

        var keys = Ranges.Default.Groups().Select(g => $"{g.Prefix}-{g.Group}").ToArray();
        Assert.Equal(keys.Order(StringComparer.Ordinal), keys);
    }

    [Fact]
    public void CustomRangesDoNotMutateDefault()
    {
        _ = Ranges.FromJson(CustomJson);

        Assert.Equal("978-0-14-143951-8", Ranges.Default.Hyphenate("9780141439518"));
        Assert.Equal("English language", Isbn.Parse("9780141439518").GroupName);
        Assert.NotEqual("custom-serial", Ranges.Default.Serial);
    }

    [Fact]
    public void CustomRangesFromFile()
    {
        var path = System.IO.Path.GetTempFileName();
        try
        {
            File.WriteAllText(path, CustomJson);
            Assert.Equal("978-0-141-43951-8", Ranges.FromFile(path).Hyphenate("9780141439518"));
        }
        finally
        {
            File.Delete(path);
        }

        var root = Ranges.FromFile(Repo.Path("ranges.json"));
        Assert.Equal(Ranges.Default.Serial, root.Serial);
        Assert.NotSame(Ranges.Default, root);
    }

    [Fact]
    public void MissingMetadataDefaultsToEmpty()
    {
        var ranges = Ranges.FromJson("""{"prefixes": {"978": [[0, 5999999, 1]]}, "groups": {"978-0": {"name": "X"}}}""");

        Assert.Equal(string.Empty, ranges.Source);
        Assert.Equal(string.Empty, ranges.Serial);
        Assert.Equal(string.Empty, ranges.Date);
        Assert.Equal("9780141439518", ranges.Hyphenate("9780141439518"));
        Assert.Null(ranges.Decode("9780141439518"));
    }

    [Theory]
    [InlineData("not json")]
    [InlineData("[]")]
    [InlineData("""{"prefixes": {}, "groups": {"978-0": {"name": "X", "ranges": []}}}""")]
    [InlineData("""{"prefixes": {"978": [[0, 5999999, 1]]}}""")]
    [InlineData("""{"prefixes": {"978": [[0, 5999999]]}, "groups": {"978-0": {"name": "X", "ranges": []}}}""")]
    [InlineData("""{"prefixes": {"978": [[0, 5999999, 8]]}, "groups": {"978-0": {"name": "X", "ranges": []}}}""")]
    [InlineData("""{"prefixes": {"978": [[5, 1, 1]]}, "groups": {"978-0": {"name": "X", "ranges": []}}}""")]
    [InlineData("""{"prefixes": {"978": [[0, 5999999, 1.5]]}, "groups": {"978-0": {"name": "X", "ranges": []}}}""")]
    [InlineData("""{"prefixes": {"978": [[0, 5999999, 1]]}, "groups": {"978-0": {"ranges": []}}}""")]
    [InlineData("""{"serial": 1, "prefixes": {"978": [[0, 5999999, 1]]}, "groups": {"978-0": {"name": "X", "ranges": []}}}""")]
    public void RejectsInvalidRangesJson(string json)
    {
        Assert.Throws<ArgumentException>(() => Ranges.FromJson(json));
    }

    [Fact]
    public void ThreadSafe()
    {
        var inputs = new[] { "9780141439518", "0-8044-2957-x", "979-10-375-0000-7", "9786270000001", "foucault" };
        var expected = inputs.Select(i => Isbn.Hyphenate(i)).ToArray();
        var expectedDecoded = inputs.Select(i => Isbn.Decode(i)).ToArray();
        var defaults = new System.Collections.Concurrent.ConcurrentBag<Ranges>();

        Parallel.For(0, 2000, n =>
        {
            defaults.Add(Ranges.Default);
            var i = n % inputs.Length;
            Assert.Equal(expected[i], Isbn.Hyphenate(inputs[i]));
            Assert.Equal(expectedDecoded[i], Isbn.Decode(inputs[i]));
            Assert.Equal(Isbn.Valid(inputs[i]), expectedDecoded[i] is not null);
        });

        Assert.All(defaults, r => Assert.Same(Ranges.Default, r));
    }

    [Fact]
    public void EmbeddedRangesMatchRootByteForByte()
    {
        var root = File.ReadAllBytes(Repo.Path("ranges.json"));

        Assert.Equal(root, File.ReadAllBytes(Repo.Path("dotnet", "src", "Bookland", "ranges.json")));

        using var stream = typeof(Ranges).Assembly.GetManifestResourceStream("Bookland.ranges.json");
        Assert.NotNull(stream);
        using var buffer = new MemoryStream();
        stream.CopyTo(buffer);
        Assert.Equal(root, buffer.ToArray());
    }
}
