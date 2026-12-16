package io.github.lineofflight.bookland;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * Minimal RFC 8259 JSON reader. Objects become {@link Map}, arrays {@link List}, integers {@link
 * Long}, other numbers {@link Double}, and {@code null} stays {@code null}. Duplicate object keys
 * are rejected.
 */
final class Json {
  private static final int MAX_DEPTH = 512;

  private final String s;
  private int pos;

  private Json(String s) {
    this.s = s;
  }

  static Object parse(String input) {
    Json p = new Json(input);
    Object value = p.value(0);
    p.skipWhitespace();
    if (p.pos != p.s.length()) {
      throw p.error("trailing characters after JSON value");
    }
    return value;
  }

  private Object value(int depth) {
    if (depth > MAX_DEPTH) {
      throw error("JSON nested too deeply");
    }
    skipWhitespace();
    if (pos >= s.length()) {
      throw error("unexpected end of JSON");
    }
    char ch = s.charAt(pos);
    return switch (ch) {
      case '{' -> object(depth);
      case '[' -> array(depth);
      case '"' -> string();
      case 't' -> literal("true", Boolean.TRUE);
      case 'f' -> literal("false", Boolean.FALSE);
      case 'n' -> literal("null", null);
      default -> {
        if (ch == '-' || (ch >= '0' && ch <= '9')) {
          yield number();
        }
        throw error("unexpected character '" + ch + "'");
      }
    };
  }

  private Map<String, Object> object(int depth) {
    pos++;
    Map<String, Object> map = new LinkedHashMap<>();
    skipWhitespace();
    if (peek() == '}') {
      pos++;
      return map;
    }
    while (true) {
      skipWhitespace();
      if (peek() != '"') {
        throw error("expected object key");
      }
      String key = string();
      expect(':');
      if (map.containsKey(key)) {
        throw error("duplicate key '" + key + "'");
      }
      map.put(key, value(depth + 1));
      skipWhitespace();
      char ch = peek();
      pos++;
      if (ch == '}') {
        return map;
      }
      if (ch != ',') {
        throw error("expected ',' or '}' in object");
      }
    }
  }

  private List<Object> array(int depth) {
    pos++;
    List<Object> list = new ArrayList<>();
    skipWhitespace();
    if (peek() == ']') {
      pos++;
      return list;
    }
    while (true) {
      list.add(value(depth + 1));
      skipWhitespace();
      char ch = peek();
      pos++;
      if (ch == ']') {
        return list;
      }
      if (ch != ',') {
        throw error("expected ',' or ']' in array");
      }
    }
  }

  private String string() {
    pos++;
    StringBuilder out = new StringBuilder();
    while (pos < s.length()) {
      char ch = s.charAt(pos++);
      if (ch == '"') {
        return out.toString();
      }
      if (ch < 0x20) {
        throw error("unescaped control character in string");
      }
      if (ch != '\\') {
        out.append(ch);
        continue;
      }
      if (pos >= s.length()) {
        break;
      }
      char esc = s.charAt(pos++);
      switch (esc) {
        case '"', '\\', '/' -> out.append(esc);
        case 'b' -> out.append('\b');
        case 'f' -> out.append('\f');
        case 'n' -> out.append('\n');
        case 'r' -> out.append('\r');
        case 't' -> out.append('\t');
        case 'u' -> out.append(hex4());
        default -> throw error("invalid escape sequence");
      }
    }
    throw error("unterminated string");
  }

  private char hex4() {
    if (pos + 4 > s.length()) {
      throw error("incomplete \\u escape");
    }
    int value = 0;
    for (int i = 0; i < 4; i++) {
      int digit = Character.digit(s.charAt(pos++), 16);
      if (digit < 0) {
        throw error("invalid hex digit in \\u escape");
      }
      value = value * 16 + digit;
    }
    return (char) value;
  }

  private Object number() {
    int start = pos;
    boolean integer = true;
    if (peek() == '-') {
      pos++;
    }
    if (peek() == '0') {
      pos++;
    } else if (!digits()) {
      throw error("invalid number");
    }
    if (peek() == '.') {
      pos++;
      integer = false;
      if (!digits()) {
        throw error("invalid number");
      }
    }
    if (peek() == 'e' || peek() == 'E') {
      pos++;
      integer = false;
      if (peek() == '+' || peek() == '-') {
        pos++;
      }
      if (!digits()) {
        throw error("invalid number");
      }
    }
    String text = s.substring(start, pos);
    if (integer) {
      try {
        return Long.parseLong(text);
      } catch (NumberFormatException e) {
        // Out of long range: fall through to double.
      }
    }
    return Double.parseDouble(text);
  }

  private boolean digits() {
    int start = pos;
    while (pos < s.length() && s.charAt(pos) >= '0' && s.charAt(pos) <= '9') {
      pos++;
    }
    return pos > start;
  }

  private Object literal(String word, Object value) {
    if (!s.startsWith(word, pos)) {
      throw error("invalid literal");
    }
    pos += word.length();
    return value;
  }

  private void expect(char ch) {
    skipWhitespace();
    if (peek() != ch) {
      throw error("expected '" + ch + "'");
    }
    pos++;
  }

  private char peek() {
    return pos < s.length() ? s.charAt(pos) : '\0';
  }

  private void skipWhitespace() {
    while (pos < s.length()) {
      char ch = s.charAt(pos);
      if (ch != ' ' && ch != '\t' && ch != '\n' && ch != '\r') {
        return;
      }
      pos++;
    }
  }

  private BooklandException error(String message) {
    return new BooklandException("invalid JSON: " + message + " at offset " + pos);
  }
}
