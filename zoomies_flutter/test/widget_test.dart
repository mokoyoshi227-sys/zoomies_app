import 'package:flutter_test/flutter_test.dart';

import 'package:zoomies/util.dart';

void main() {
  test('money, dates and phones are shown the way the web app shows them', () {
    expect(fmt(1234567), '1,234,567₮');
    expect(addDays('2026-12-31', 1), '2027-01-01');
    expect(prettyDate('2026-03-07'), '2026.03.07');
    expect(fmtPhone('99112233'), '9911 2233');
    expect(phoneOk('9911 2233'), isTrue);
    expect(hm('09:30:00'), '09:30');
  });
}
