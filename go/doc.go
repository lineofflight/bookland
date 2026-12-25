// Package bookland validates, converts, and hyphenates ISBNs offline, using the
// official ISBN ranges. It also cleans, parses, and decodes ISBN-10 and ISBN-13
// identifiers, with zero external dependencies.
//
// An immutable snapshot of the International ISBN Agency range table
// (ranges.json) is embedded at compile time and exposed via [Default]. The
// top-level [Hyphenate] and [Decode] functions use [Default]. Callers that need
// to inspect or apply a fresher snapshot can load one with [Load] or [LoadFile]
// without mutating global state.
//
// Bad check digits are never silently repaired: [Parse] returns a
// [*CheckDigitError] carrying Given, Corrected, and canonical ISBN13 values,
// while [To13], [To10], and [Decode] reject inputs with invalid check digits.
package bookland
