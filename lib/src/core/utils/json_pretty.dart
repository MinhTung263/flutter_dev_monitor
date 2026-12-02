import 'dart:convert';

/// Định dạng nội dung phản hồi dạng JSON để hiển thị. Thuần Dart.
///
/// Chịu được các trường hợp hay gặp ở API của trang web (WebView):
/// * ký tự BOM đầu chuỗi, tiền tố chống XSSI `)]}'`;
/// * JSON bị mã hoá hai lần (cả JSON nằm trong một chuỗi);
/// * JSON bị CẮT (phản hồi quá lớn) — không parse được nhưng vẫn thụt lề
///   theo dấu ngoặc.
abstract final class JsonPretty {
  /// Bỏ BOM / tiền tố XSSI và khoảng trắng hai đầu.
  static String normalize(String raw) {
    var t = raw.trim();
    if (t.startsWith('﻿')) t = t.substring(1).trimLeft();
    if (t.startsWith(")]}'")) {
      final nl = t.indexOf('\n');
      t = nl < 0 ? t.substring(4) : t.substring(nl + 1);
      t = t.trimLeft();
    }
    return t;
  }

  static bool looksLikeJson(String raw) {
    final t = normalize(raw);
    return t.startsWith('{') || t.startsWith('[');
  }

  /// JSON thụt lề 2 khoảng trắng; không phải JSON thì trả nguyên văn.
  static String format(String raw) {
    final t = normalize(raw);
    if (!(t.startsWith('{') || t.startsWith('[') || t.startsWith('"'))) {
      return raw;
    }
    try {
      Object? decoded = jsonDecode(t);
      // Mã hoá hai lần: "{\"a\":1}".
      if (decoded is String) {
        final inner = normalize(decoded);
        if (!(inner.startsWith('{') || inner.startsWith('['))) return raw;
        decoded = jsonDecode(inner);
      }
      return const JsonEncoder.withIndent('  ').convert(decoded);
    } catch (_) {
      return t.startsWith('"') ? raw : indentLoose(t);
    }
  }

  /// Thụt lề theo dấu ngoặc mà không cần JSON hợp lệ (vd. bị cắt giữa
  /// chừng). Bỏ qua ký tự trong chuỗi, giữ nguyên nội dung.
  static String indentLoose(String s) {
    final out = StringBuffer();
    var depth = 0;
    var inString = false;
    var escaped = false;
    void newline() {
      out.write('\n');
      out.write('  ' * (depth < 0 ? 0 : depth));
    }

    for (var i = 0; i < s.length; i++) {
      final c = s[i];
      if (inString) {
        out.write(c);
        if (escaped) {
          escaped = false;
        } else if (c == r'\') {
          escaped = true;
        } else if (c == '"') {
          inString = false;
        }
        continue;
      }
      switch (c) {
        case '"':
          inString = true;
          out.write(c);
        case '{':
        case '[':
          // Ngoặc rỗng "{}" / "[]" giữ trên một dòng.
          var j = i + 1;
          while (j < s.length && _isSpace(s[j])) {
            j++;
          }
          if (j < s.length && s[j] == (c == '{' ? '}' : ']')) {
            out.write(c == '{' ? '{}' : '[]');
            i = j;
          } else {
            out.write(c);
            depth++;
            newline();
          }
        case '}':
        case ']':
          depth--;
          newline();
          out.write(c);
        case ',':
          out.write(c);
          newline();
        case ':':
          out.write(': ');
        default:
          if (!_isSpace(c)) out.write(c);
      }
    }
    return out.toString();
  }

  static bool _isSpace(String c) =>
      c == ' ' || c == '\n' || c == '\r' || c == '\t';
}
