using System.Text.Json;
using Xunit;

namespace Bookland.Tests;

public class ConformanceTests
{
    private static readonly JsonElement Spec = JsonDocument.Parse(File.ReadAllText(Repo.Path("spec", "tests.json"))).RootElement;

    public static TheoryData<int> Cases(string key)
    {
        var data = new TheoryData<int>();
        for (var i = 0; i < Spec.GetProperty(key).GetArrayLength(); i++)
        {
            data.Add(i);
        }

        return data;
    }

    private static JsonElement Case(string key, int index) => Spec.GetProperty(key)[index];

    private static string Input(JsonElement c) => c.GetProperty("input").GetString()!;

    private static string? ExpectedString(JsonElement c) => c.GetProperty("expected").GetString();

    private static bool ExpectedBool(JsonElement c) => c.GetProperty("expected").GetBoolean();

    [Fact]
    public void CoversEveryOperation()
    {
        var keys = Spec.EnumerateObject().Select(p => p.Name).Order().ToArray();
        Assert.Equal(
            new[] { "check_digit_10", "check_digit_13", "clean", "decode", "groups", "hyphenate", "language", "parse", "to_10", "to_13", "valid", "valid_10", "valid_13", "valid_check_digit" },
            keys);
    }

    [Theory]
    [MemberData(nameof(Cases), "clean")]
    public void Clean(int i)
    {
        var c = Case("clean", i);
        Assert.Equal(ExpectedString(c), Isbn.Clean(Input(c)));
    }

    [Theory]
    [MemberData(nameof(Cases), "check_digit_10")]
    public void CheckDigit10(int i)
    {
        var c = Case("check_digit_10", i);
        Assert.Equal(ExpectedString(c), Isbn.CheckDigit10(Input(c)));
    }

    [Theory]
    [MemberData(nameof(Cases), "check_digit_13")]
    public void CheckDigit13(int i)
    {
        var c = Case("check_digit_13", i);
        Assert.Equal(ExpectedString(c), Isbn.CheckDigit13(Input(c)));
    }

    [Theory]
    [MemberData(nameof(Cases), "valid_10")]
    public void Valid10(int i)
    {
        var c = Case("valid_10", i);
        Assert.Equal(ExpectedBool(c), Isbn.Valid10(Input(c)));
        Assert.Equal(ExpectedBool(c), Ranges.Default.Valid10(Input(c)));
    }

    [Theory]
    [MemberData(nameof(Cases), "valid_13")]
    public void Valid13(int i)
    {
        var c = Case("valid_13", i);
        Assert.Equal(ExpectedBool(c), Isbn.Valid13(Input(c)));
        Assert.Equal(ExpectedBool(c), Ranges.Default.Valid13(Input(c)));
    }

    [Theory]
    [MemberData(nameof(Cases), "valid")]
    public void Valid(int i)
    {
        var c = Case("valid", i);
        Assert.Equal(ExpectedBool(c), Isbn.Valid(Input(c)));
        Assert.Equal(ExpectedBool(c), Ranges.Default.Valid(Input(c)));
    }

    [Theory]
    [MemberData(nameof(Cases), "valid_check_digit")]
    public void ValidCheckDigit(int i)
    {
        var c = Case("valid_check_digit", i);
        Assert.Equal(ExpectedBool(c), Isbn.ValidCheckDigit(Input(c)));
    }

    [Theory]
    [MemberData(nameof(Cases), "parse")]
    public void Parse(int i)
    {
        var c = Case("parse", i);
        var input = Input(c);
        switch (c.GetProperty("status").GetString())
        {
            case "valid":
                var isbn = Isbn.Parse(input);
                Assert.Equal(c.GetProperty("isbn13").GetString(), isbn.Isbn13);
                Assert.Equal(isbn.Isbn13, isbn.ToString());
                break;
            case "not_isbn":
                Assert.Throws<InvalidIsbnException>(() => Isbn.Parse(input));
                break;
            case "unassigned":
                Assert.Throws<UnassignedIsbnException>(() => Isbn.Parse(input));
                Assert.Throws<UnassignedIsbnException>(() => Ranges.Default.Parse(input));
                break;
            case "check_digit":
                var e = Assert.Throws<InvalidCheckDigitException>(() => Isbn.Parse(input));
                Assert.Equal(c.GetProperty("given").GetString(), e.Given);
                Assert.Equal(c.GetProperty("corrected").GetString(), e.Corrected);
                Assert.Equal(c.GetProperty("isbn13").GetString(), e.Isbn13);
                break;
            default:
                Assert.Fail($"unknown status in parse case {i}");
                break;
        }
    }

    [Theory]
    [MemberData(nameof(Cases), "to_13")]
    public void To13(int i)
    {
        var c = Case("to_13", i);
        Assert.Equal(ExpectedString(c), Isbn.To13(Input(c)));
        Assert.Equal(ExpectedString(c), Ranges.Default.To13(Input(c)));
    }

    [Theory]
    [MemberData(nameof(Cases), "to_10")]
    public void To10(int i)
    {
        var c = Case("to_10", i);
        Assert.Equal(ExpectedString(c), Isbn.To10(Input(c)));
        Assert.Equal(ExpectedString(c), Ranges.Default.To10(Input(c)));
    }

    [Theory]
    [MemberData(nameof(Cases), "hyphenate")]
    public void Hyphenate(int i)
    {
        var c = Case("hyphenate", i);
        Assert.Equal(ExpectedString(c), Isbn.Hyphenate(Input(c)));
        Assert.Equal(ExpectedString(c), Ranges.Default.Hyphenate(Input(c)));
    }

    [Theory]
    [MemberData(nameof(Cases), "decode")]
    public void Decode(int i)
    {
        var c = Case("decode", i);
        var decoded = Isbn.Decode(Input(c));
        var expected = c.GetProperty("expected");
        if (expected.ValueKind == JsonValueKind.Null)
        {
            Assert.Null(decoded);
            return;
        }

        Assert.NotNull(decoded);
        Assert.Equal(expected.GetProperty("isbn13").GetString(), decoded.Isbn13);
        Assert.Equal(expected.GetProperty("isbn10").GetString(), decoded.Isbn10);
        Assert.Equal(expected.GetProperty("hyphenated").GetString(), decoded.Hyphenated);
        Assert.Equal(expected.GetProperty("prefix").GetString(), decoded.Prefix);
        Assert.Equal(expected.GetProperty("group").GetString(), decoded.Group);
        Assert.Equal(expected.GetProperty("group_name").GetString(), decoded.GroupName);
        Assert.Equal(expected.GetProperty("registrant").GetString(), decoded.Registrant);
        Assert.Equal(expected.GetProperty("publication").GetString(), decoded.Publication);
        Assert.Equal(expected.GetProperty("check_digit").GetString(), decoded.CheckDigit);
        Assert.Equal(expected.GetProperty("assigned").GetBoolean(), decoded.Assigned);
        Assert.Equal(expected.GetProperty("language").GetString(), decoded.Language);
    }

    [Theory]
    [MemberData(nameof(Cases), "language")]
    public void Language(int i)
    {
        var c = Case("language", i);
        Assert.Equal(ExpectedString(c), Isbn.LanguageOf(Input(c)));
    }

    [Theory]
    [MemberData(nameof(Cases), "groups")]
    public void Groups(int i)
    {
        var c = Case("groups", i);
        var group = Ranges.Default.Groups().SingleOrDefault(g => $"{g.Prefix}-{g.Group}" == Input(c));
        Assert.Equal(ExpectedString(c), group?.Name);
    }
}
