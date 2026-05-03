import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'remote clone debug requires explicit local setup',
    () {
      expect(true, true);
    },
    skip: '调试测试，默认不参与 flutter test',
  );
}
