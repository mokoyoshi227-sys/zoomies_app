import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zoomies/models.dart';
import 'package:zoomies/screens/status_edit.dart';
import 'package:zoomies/status_look.dart';
import 'package:zoomies/store.dart';

void main() {
  setUp(() => GoogleFonts.config.allowRuntimeFetching = false);

  /// the box around the words is inside the stage
  void inside(StatusText x) {
    final b = x.bounds(x.measure().$1), w = b.width / 2 / stageW, h = b.height / 2 / stageH;
    expect(x.x - w, greaterThanOrEqualTo(0));
    expect(x.x + w, lessThanOrEqualTo(1));
    expect(x.y - h, greaterThanOrEqualTo(0));
    expect(x.y + h, lessThanOrEqualTo(1));
  }

  testWidgets('words of a status are dragged with a finger and never leave the screen', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    st.profiles = [Pet(id: 'd1', k: 'dog', name: 'A', sex: 'Эр', birth: '2023-09-12', breed: '', weight: '1', tag: 'Z', cloud: true)];
    st.cur = 'd1';
    await t.pumpWidget(const MaterialApp(home: StatusEditor()));
    await t.pump(const Duration(milliseconds: 300));
    await t.enterText(find.byType(TextField), 'Сайн уу');
    await t.pump();
    await t.tap(find.text('Болсон'));
    await t.pump(const Duration(seconds: 1));
    final x = ((t.state(find.byType(StatusEditor)) as dynamic).texts as List<StatusText>).single;
    Offset at() => Offset(x.x * 390, 422 + (x.y - .5) * 390 * 16 / 9);

    final from = at();
    var g = await t.startGesture(from);
    for (var i = 0; i < 10; i++) {
      await g.moveBy(const Offset(3, 8));
    }
    await g.up();
    await t.pump(const Duration(milliseconds: 300));
    expect((at() - from - const Offset(30, 80)).distance, lessThan(2));

    for (final to in const [Offset(900, 0), Offset(-900, 0), Offset(0, -900)]) {
      g = await t.startGesture(at());
      for (var i = 0; i < 10; i++) {
        await g.moveBy(to / 10);
      }
      await g.up();
      await t.pump(const Duration(milliseconds: 300));
      inside(x);
    }
  });

  testWidgets('long, big and turned words still fit', (t) async {
    for (final s in ['Өнөөдөр Хоггийтой хамт цэцэрлэгт хүрээлэнгээр зугаалж байна', 'нэг ' * 74, 'ө' * 300]) {
      for (final r in [0.0, .7, 1.57, -2.5]) {
        inside(StatusText(s: s, x: .95, y: .02, z: 110, r: r, back: 1)..fit());
      }
    }
  });
}
