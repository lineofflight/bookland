# Bookland JS/TS Package

- Target: Universal ES2022 ESM (`@lineofflight/bookland`), zero runtime dependencies, no `node:*` imports in `src/`, immutable `Ranges` and frozen `Decoded` objects.
- Version: `2.0.0` in `package.json` and `package-lock.json` using plain SemVer, with patch bumps for range snapshot updates.
- Embedded ranges: `src/ranges-data.ts` is generated from `../ranges.json` via `npm run sync-ranges` (`node ./scripts/sync-ranges.mjs`) with zero drift verified in tests.
- API: `clean`, `checkDigit10`, `checkDigit13`, `validCheckDigit`, `valid10`, `valid13`, `valid`, `parse`, `to13`, `to10`, `hyphenate`, `decode`, `language`, `Ranges` (`default`, `fromJSON`, `groups`, `valid10`, `valid13`, `valid`, `parse`, `to13`, `to10`, `hyphenate`, `decode`), `Decoded`, `Group`, and `BooklandError` (`InvalidISBNError`, `UnassignedISBNError`, `CheckDigitError`).
- Validity: `valid`, `valid10`, `valid13`, `parse`, `to13`, `to10`, and `decode` require an assigned range, so the package-level functions delegate to `Ranges.default()` and live in `src/ranges.ts`. `parse` checks shape, then assignment, then check digit. `validCheckDigit` in `src/isbn.ts` never consults ranges.
- Commands: `npm run build` (`tsc -p tsconfig.build.json`), `npm run check` (`npm run lint` and `npm run typecheck`, which builds first so `test/types.ts` checks the emitted declarations), `npm test` (`npm run build && node --test`), and `npm pack --dry-run`.
