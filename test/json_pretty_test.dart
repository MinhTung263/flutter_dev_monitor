import 'dart:convert';

import 'package:flutter_dev_monitor/src/core/utils/json_pretty.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const pretty = '{\n  "a": 1,\n  "b": [\n    1,\n    2\n  ]\n}';

  test('JSON hợp lệ → thụt lề', () {
    expect(JsonPretty.format('{"a":1,"b":[1,2]}'), pretty);
  });

  test('BOM và tiền tố chống XSSI', () {
    expect(JsonPretty.format('﻿{"a":1,"b":[1,2]}'), pretty);
    expect(JsonPretty.format(")]}'\n{\"a\":1,\"b\":[1,2]}"), pretty);
    expect(JsonPretty.looksLikeJson('﻿  [1]'), isTrue);
  });

  test('JSON mã hoá hai lần', () {
    expect(JsonPretty.format(jsonEncode('{"a":1,"b":[1,2]}')), pretty);
    // Chuỗi thường trong ngoặc kép: giữ nguyên.
    expect(JsonPretty.format('"xin chào"'), '"xin chào"');
  });

  test('JSON bị cắt giữa chừng vẫn thụt lề, không đụng vào chuỗi', () {
    final cut = '{"data":[{"ten":"Cà phê, sữa {đá}","gia":25000},{"ten":"Trà';
    expect(
      JsonPretty.format(cut),
      '{\n'
      '  "data": [\n'
      '    {\n'
      '      "ten": "Cà phê, sữa {đá}",\n'
      '      "gia": 25000\n'
      '    },\n'
      '    {\n'
      '      "ten": "Trà',
    );
  });

  test('ngoặc rỗng giữ một dòng; văn bản thường giữ nguyên', () {
    expect(
      JsonPretty.indentLoose('{"a":{},"b":[ ]'),
      '{\n  "a": {},\n  "b": []',
    );
    expect(JsonPretty.format('<html>ok</html>'), '<html>ok</html>');
  });
}
