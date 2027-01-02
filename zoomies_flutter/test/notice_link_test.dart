import 'package:flutter_test/flutter_test.dart';
import 'package:zoomies/main.dart';

// what the links on a phone's notifications lead to (android/…/Notices.kt and supabase/functions/push write them)
void main() {
  const id = '0B9f2c1e-1111-4222-8333-444455556666';

  test('«Авах» on a call answers that call', () {
    expect(answerLink('./#answer=$id'), id.toLowerCase());
  });
  test('tapping the call itself only shows it ringing', () {
    expect(answerLink('./#call=$id'), isNull);
  });
  test('a chat, and anything that is not an id, answers nothing', () {
    for (final l in ['', './', './#chat=$id', './#answer=', './#answer=1', './#answer=$id&x']) {
      expect(answerLink(l), isNull, reason: l);
    }
    expect(chatLink('./#answer=$id'), isNull);
  });
}
