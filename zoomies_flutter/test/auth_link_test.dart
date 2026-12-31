import 'package:flutter_test/flutter_test.dart';
import 'package:zoomies/platform/platform_io.dart';

void main() {
  test('the return address from Google is read once, and nothing else is taken for it', () {
    expect(authReturn('mn.zoomies.zoomies://login?code=abc-1'), (code: 'abc-1', error: ''));
    expect(authReturn('mn.zoomies.zoomies://login?code=abc-1'), isNull); // the same link again
    expect(authReturn('mn.zoomies.zoomies://login/?code=abc-2'), (code: 'abc-2', error: ''));
    expect(authReturn('mn.zoomies.zoomies://login?error=access_denied&error_description=x#error=access_denied'), (code: '', error: 'access_denied'));
    expect(authReturn('mn.zoomies.zoomies://login#error=server_error&error_code=bad_oauth_state'), (code: '', error: 'bad_oauth_state'));
    expect(authReturn('mn.zoomies.zoomies://login'), isNull);
    expect(authReturn('mn.zoomies.zoomies://other?code=abc-3'), isNull);
    expect(authReturn('https://example.com/?code=abc-4'), isNull);
    expect(authReturn(''), isNull);
    expect(Uri.parse(appAddress()).scheme, 'mn.zoomies.zoomies');
  });
}
