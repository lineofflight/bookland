using System;

namespace Bookland;

/// <summary>Base class for errors raised by Bookland.</summary>
public class BooklandException : Exception
{
    /// <summary>Creates an exception with a default message.</summary>
    public BooklandException()
    {
    }

    /// <summary>Creates an exception with the given message.</summary>
    /// <param name="message">The error message.</param>
    public BooklandException(string message)
        : base(message)
    {
    }

    /// <summary>Creates an exception with the given message and inner exception.</summary>
    /// <param name="message">The error message.</param>
    /// <param name="innerException">The exception that caused this one.</param>
    public BooklandException(string message, Exception innerException)
        : base(message, innerException)
    {
    }
}

/// <summary>Thrown when an input is not shaped like an ISBN-10 or ISBN-13.</summary>
public class InvalidIsbnException : BooklandException
{
    /// <summary>Creates an exception with a default message.</summary>
    public InvalidIsbnException()
    {
    }

    /// <summary>Creates an exception with the given message.</summary>
    /// <param name="message">The error message.</param>
    public InvalidIsbnException(string message)
        : base(message)
    {
    }

    /// <summary>Creates an exception with the given message and inner exception.</summary>
    /// <param name="message">The error message.</param>
    /// <param name="innerException">The exception that caused this one.</param>
    public InvalidIsbnException(string message, Exception innerException)
        : base(message, innerException)
    {
    }
}

/// <summary>
/// Thrown when an input is shaped like an ISBN but lies outside the ranges the International ISBN Agency has
/// assigned, so it is not an ISBN. <c>979-0</c> ISMNs for printed music are the common case.
/// </summary>
public class UnassignedIsbnException : BooklandException
{
    /// <summary>Creates an exception with a default message.</summary>
    public UnassignedIsbnException()
    {
    }

    /// <summary>Creates an exception with the given message.</summary>
    /// <param name="message">The error message.</param>
    public UnassignedIsbnException(string message)
        : base(message)
    {
    }

    /// <summary>Creates an exception with the given message and inner exception.</summary>
    /// <param name="message">The error message.</param>
    /// <param name="innerException">The exception that caused this one.</param>
    public UnassignedIsbnException(string message, Exception innerException)
        : base(message, innerException)
    {
    }
}

/// <summary>Thrown when an input is in an assigned range but its check digit is wrong.</summary>
public class InvalidCheckDigitException : BooklandException
{
    /// <summary>Creates an exception describing a mistyped check digit.</summary>
    /// <param name="given">The cleaned input as given.</param>
    /// <param name="corrected">The input with its check digit corrected, in the same form (ISBN-10 or ISBN-13).</param>
    /// <param name="isbn13">The corrected canonical ISBN-13.</param>
    public InvalidCheckDigitException(string given, string corrected, string isbn13)
        : base($"Invalid check digit for {given} (expected {corrected})")
    {
        Given = given;
        Corrected = corrected;
        Isbn13 = isbn13;
    }

    /// <summary>The cleaned input as given.</summary>
    public string Given { get; }

    /// <summary>The input with its check digit corrected, in the same form (ISBN-10 or ISBN-13).</summary>
    public string Corrected { get; }

    /// <summary>The corrected canonical ISBN-13.</summary>
    public string Isbn13 { get; }
}
