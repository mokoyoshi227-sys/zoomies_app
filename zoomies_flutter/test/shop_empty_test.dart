import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zoomies/models.dart';
import 'package:zoomies/screens/shop.dart';
import 'package:zoomies/store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> start(Map<String, Object> saved) async {
    SharedPreferences.setMockInitialValues(saved);
    st.products = [];
    st.shopKnown = false;
    await st.init();
  }

  test('no sample goods on a first visit, nor when the shop was left empty', () async {
    await start({});
    expect(st.products, isEmpty);
    expect(st.shopKnown, isFalse);

    await start({'zoomies.catalog.v1': jsonEncode({'products': [], 'at': 1})});
    expect(st.products, isEmpty);
    expect(st.shopKnown, isTrue);
  });

  test('goods from the last visit are still there at once', () async {
    await start({'zoomies.catalog.v1': jsonEncode({'products': [{'id': 'a', 'name': 'Хоол', 'price': 1000, 'pets': ['dog']}], 'at': 1})});
    expect(st.products.single.n, 'Хоол');
    expect(st.shopKnown, isTrue);
  });

  testWidgets('an empty shop says so', (t) async {
    Future<void> show() => t.pumpWidget(MaterialApp(home: Scaffold(body: NoGoods(key: UniqueKey()))));
    st.products = [];
    st.shopKnown = false;
    await show();
    expect(find.text('Бараа ачаалж байна…'), findsOneWidget);
    st.shopKnown = true;
    await show();
    expect(find.text('Одоогоор бараа алга. Удахгүй нэмэгдэнэ.'), findsOneWidget);
    st.products = [Product(id: 'a', n: 'Хоол', d: '', price: 1, pets: ['dog'])];
    await show();
    expect(find.text('Энэ ангилалд одоогоор бараа алга.'), findsOneWidget);
  });
}
