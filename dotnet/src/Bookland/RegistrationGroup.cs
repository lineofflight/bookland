namespace Bookland;

/// <summary>A registration group in a range table.</summary>
/// <param name="Prefix">The GS1 prefix, <c>978</c> or <c>979</c>.</param>
/// <param name="Group">The registration group digits, such as <c>0</c> or <c>627</c>.</param>
/// <param name="Name">The International ISBN Agency's name for the group.</param>
public sealed record RegistrationGroup(string Prefix, string Group, string Name);
