import {
  type BooklandError,
  CheckDigitError,
  checkDigit10,
  checkDigit13,
  clean,
  type Decoded,
  decode,
  type Group,
  hyphenate,
  InvalidISBNError,
  language,
  parse,
  Ranges,
  to10,
  to13,
  UnassignedISBNError,
  valid,
  valid10,
  valid13,
  validCheckDigit,
} from "../dist/index.js";

export function verifyCompileTimeTypes(): void {
  const cleaned: string = clean("ISBN 978-0-14-143951-8");
  const cd10: string | null = checkDigit10("014143951");
  const cd13: string | null = checkDigit13("978014143951");
  const v10: boolean = valid10("0141439513");
  const v13: boolean = valid13("9780141439518");
  const v: boolean = valid("0141439513");
  const vcd: boolean = validCheckDigit("9790006500017");
  const canonical: string = parse("0141439513");
  const as13: string | null = to13("0141439513");
  const as10: string | null = to10("9780141439518");
  const hyph: string = hyphenate("9780141439518");
  const lang: string | null = language("9780141439518");
  const info: Decoded | null = decode("9780141439518");

  if (info !== null) {
    const prefix: "978" | "979" = info.prefix;
    const parts: string[] = [info.group, info.groupName, info.registrant, info.publication];
    const optional: (string | null)[] = [info.isbn10, info.language];
    // @ts-expect-error Decoded fields are readonly
    info.isbn13 = "9780000000002";
    // @ts-expect-error Decoded has no assigned flag
    void info.assigned;
    void [prefix, parts, optional];
  }

  const ranges: Ranges = Ranges.default();
  const fromStr: Ranges = Ranges.fromJSON("{}");
  const fromBytes: Ranges = Ranges.fromJSON(new Uint8Array());
  const groups: readonly Group[] = ranges.groups();
  const rv: boolean =
    ranges.valid("0141439513") && ranges.valid10("0141439513") && ranges.valid13("9780141439518");
  const rParsed: string = ranges.parse("0141439513");
  const r13: string | null = ranges.to13("0141439513");
  const r10: string | null = ranges.to10("9780141439518");
  const rHyph: string = ranges.hyphenate("9780141439518");
  const rInfo: Decoded | null = ranges.decode("9780141439518");
  // @ts-expect-error Ranges constructor is private
  new Ranges();
  // @ts-expect-error Ranges metadata is readonly
  ranges.serial = "other";

  const err = new CheckDigitError("0141439510", "0141439513", "9780141439518");
  const baseErr: BooklandError = new InvalidISBNError();
  const unassignedErr: BooklandError = new UnassignedISBNError();
  // @ts-expect-error CheckDigitError fields are readonly
  err.given = "other";

  void [
    cleaned,
    cd10,
    cd13,
    v10,
    v13,
    v,
    vcd,
    canonical,
    as13,
    as10,
    hyph,
    lang,
    fromStr,
    fromBytes,
    groups,
    rv,
    rParsed,
    r13,
    r10,
    rHyph,
    rInfo,
    baseErr,
    unassignedErr,
  ];
}
