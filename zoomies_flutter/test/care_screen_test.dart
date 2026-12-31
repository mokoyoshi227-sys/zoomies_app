import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zoomies/care.dart';
import 'package:zoomies/care_match.dart';
import 'package:zoomies/screens/care_catch.dart';
import 'package:zoomies/screens/care_match.dart';
import 'package:zoomies/screens/care_screen.dart';
import 'package:zoomies/store.dart';
import 'package:zoomies/widgets/common.dart' show navKey;
import 'package:zoomies/widgets/pup.dart' show pupHead;

void main() {
  setUp(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
    st.prefs = await SharedPreferences.getInstance();
  });

  Future<CareScreenState> start(WidgetTester t, [Size size = const Size(390, 844)]) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(navigatorKey: navKey, home: const CareScreen()));
    await wait(t, 1);
    return t.state(find.byType(CareScreen));
  }

  testWidgets('a tap on food feeds it, and a full puppy refuses', (t) async {
    final s = await start(t);
    await t.tap(find.text('Хооллох'));
    await wait(t, .5);
    final before = s.c.food;
    await t.tap(find.text('Хуурай хоол'));
    await wait(t, 1);
    expect(s.c.food, before + 18);
    s.c.food = 100;
    await wait(t, 2);
    await t.tap(find.text('Хуурай хоол'));
    await wait(t, 1);
    expect(s.c.food, 100);
    await end(t);
  });

  testWidgets('soap makes foam, water takes it away, and then it is clean', (t) async {
    final s = await start(t);
    await t.tap(find.text('Угаах'));
    await wait(t, .5);
    final g = await t.startGesture(s.toStage(const Offset(120, 200)));
    // one long rub in one place: a little foam, and the water does not start by itself
    for (var i = 0; i < 60; i++) {
      await g.moveTo(s.toStage(Offset(110 + (i % 2) * 14, 190)));
      await t.pump(const Duration(milliseconds: 16));
    }
    expect((s.rinse, s.soaped), (false, false));
    for (var i = 0; i < 160; i++) {
      await g.moveTo(s.toStage(Offset(110 + (i * 37) % 100, 150 + (i * 53) % 220)));
      await t.pump(const Duration(milliseconds: 16));
    }
    expect((s.rinse, s.soaped), (false, true));
    await g.up();
    await t.tap(find.text('Угаах').first);
    await wait(t, .3);
    expect(s.rinse, isTrue);
    await g.down(s.toStage(const Offset(120, 100)));
    expect(s.c.clean, lessThan(60));
    for (var i = 0; i < 400 && s.soaped; i++) {
      await g.moveTo(s.toStage(Offset(50 + (i * 41) % 220, 60 + (i * 29) % 320)));
      await t.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    expect(s.c.clean, 100);
    expect(s.foam, isEmpty);
    expect(s.rinse, isTrue); // stays on the water: the finger does not start soaping again
    await end(t);
  });

  testWidgets('the eyes follow food carried by hand', (t) async {
    final s = await start(t);
    await t.tap(find.text('Хооллох'));
    await wait(t, .5);
    final before = s.c.food;
    final g = await t.startGesture(t.getCenter(find.text('Хуурай хоол')));
    for (final (to, dx, dy) in [(Offset(30, s.ground - 20), -1, 1), (Offset(370, s.ground - 20), 1, 1), (Offset(370, s.top - 60), 1, -1), (Offset(20, s.top - 60), -1, -1)]) {
      for (var i = 0; i < 20; i++) {
        await g.moveTo(to + Offset(i % 2, 0));
        await t.pump(const Duration(milliseconds: 16));
      }
      expect(s.pose.look.dx * dx, greaterThan(.8));
      expect(s.pose.look.dy * dy, greaterThan(.5));
    }
    await g.moveTo(s.toStage(const Offset(160, 260)));
    await g.up();
    await wait(t, 1);
    expect(s.carried, isNull);
    expect(s.c.food, before + 18);
    await end(t);
  });

  testWidgets('it runs after the ball and catches it', (t) async {
    final s = await start(t);
    await t.tap(find.text('Тоглох'));
    await wait(t, .5);
    final coins = s.c.coins;
    for (final v in [const Offset(-200, -300), const Offset(-60, -10), const Offset(20, -250)]) {
      await t.flingFrom(s.ballAt, v, 1200);
      await wait(t, 6);
      expect(s.ball, 'rest');
    }
    await t.tapAt(s.ballAt); // only a tap: it flies by itself
    await wait(t, 6);
    expect(s.c.coins, coins + 4);
    await end(t);
  });

  testWidgets('clothes: bought with coins, tried on at once', (t) async {
    final s = await start(t);
    s.c.coins = 30;
    await t.tap(find.text('Хувцас').last);
    await wait(t, .3);
    expect(s.shelves, isFalse); // on the way there
    await wait(t, 1.5);
    expect(s.shelves, isTrue);
    expect(s.toStage(pupHead).dx, lessThan(s.closetBox.left)); // it stands beside the wardrobe
    await t.tap(find.text('Ноосон малгай'));
    await wait(t, .5);
    expect((s.c.wear['hat'], s.c.coins), ('beanie', 5));
    await t.tap(find.text('Туузан зангиа'));
    await wait(t, .5);
    expect(s.c.wear['hat'], 'bow');
    await end(t);
  });

  testWidgets('a round of catching ends by itself and pays coins', (t) async {
    final s = await start(t);
    await t.tap(find.text('Тоглох'));
    await wait(t, .5);
    await t.tap(find.text('Амттан\nбарих'));
    await wait(t, .5);
    final CatchGameState g = t.state(find.byType(CatchGame));
    final coins = s.c.coins, level = s.c.level;
    for (var i = 0; i < 3200 && !g.over; i++) {
      final good = g.falls.where((f) => f.points > 0);
      if (good.isNotEmpty) g.goal = good.first.at.dx - 195;
      g.lives = 3;
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(g.over, isTrue);
    expect(g.score, greaterThan(10));
    expect(s.c.coins, coins + g.score ~/ 3 + 20 * (s.c.level - level));
    await wait(t, 1);
    await t.tap(find.text('Болсон'));
    await wait(t, .5);
    expect(find.byType(CatchGame), findsNothing);
    await end(t);
  });

  Future<MatchGameState> level(WidgetTester t, [String n = '1']) async {
    await t.tap(find.text('Тоглох'));
    await wait(t, .5);
    await t.tap(find.text('Ижлийг\nнийлүүлэх'));
    await wait(t, .6);
    await t.tap(find.text(n));
    await wait(t, .7);
    await t.tap(find.text('Эхлэх'));
    await wait(t, .5);
    return t.state(find.byType(MatchGame));
  }

  Future<void> rest(WidgetTester t, MatchGameState g) async {
    for (var i = 0; i < 3000 && !g.resting; i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
  }

  testWidgets('a level of matching: swipes, a refused swap, the win and the next level', (t) async {
    final s = await start(t);
    final g = await level(t);
    expect(g.hud.top, greaterThan(0));
    expect(g.box.top, greaterThan(g.hud.bottom));
    expect(g.box.bottom, lessThan(844));
    Offset at(int i) => g.centre(i % MatchBoard.cols, i ~/ MatchBoard.cols);

    // a swap that makes no line goes back, and costs nothing
    final bad = [for (var i = 0; i < 60; i++) if (MatchBoard.near(i, i + 1) && !g.board.canSwap(i, i + 1)) i].first;
    final kinds = [for (final p in g.board.at) p!.kind];
    await t.dragFrom(at(bad), Offset(g.cell, 0), touchSlopX: 0);
    await wait(t, 1);
    expect([for (final p in g.board.at) p!.kind], kinds);
    expect(g.left, g.level.moves);

    final coins = s.c.coins, rank = s.c.level;
    for (var n = 0; n < 3; n++) {
      final (a, b) = g.board.hint()!;
      if (n == 2) g.tally.left[0] = 0; // the goal is reached with this one
      if (n.isEven) {
        await t.dragFrom(at(a), at(b) - at(a), touchSlopX: 0, touchSlopY: 0);
      } else {
        await t.tapAt(at(a)); // or one tap on each
        await t.pump(const Duration(milliseconds: 16));
        await t.tapAt(at(b));
      }
      expect(g.left, g.level.moves - 1 - n);
      await rest(t, g);
    }
    expect(g.card, 'won');
    expect(g.left, 0); // the moves left over turned into points
    expect(g.score, greaterThan(g.level.moves * 40));
    expect(s.c.stars, [g.stars]);
    expect(g.won, 10 + g.stars * 5);
    expect(s.c.coins, coins + g.won + 20 * (s.c.level - rank));
    await wait(t, 1);
    await t.tap(find.text('Дараагийн үе'));
    await wait(t, .8);
    expect(find.text('2-р үе'), findsOneWidget);
    await t.tap(find.text('Эхлэх'));
    await wait(t, .5);
    expect((t.state(find.byType(MatchGame)) as MatchGameState).level.n, 2);
    await end(t);
  });

  testWidgets('a level that is lost can be tried again; the gear stops the game', (t) async {
    final s = await start(t);
    final g = await level(t);
    g.left = 1;
    g.tally.left[0] = 99;
    final (a, b) = g.board.hint()!;
    await t.dragFrom(g.centre(a % 7, a ~/ 7), g.centre(b % 7, b ~/ 7) - g.centre(a % 7, a ~/ 7), touchSlopX: 0, touchSlopY: 0);
    await rest(t, g);
    expect(g.card, 'lost');
    expect(s.c.stars, isEmpty);
    await wait(t, 1);
    await t.tap(find.text('Дахин оролдох'));
    await wait(t, .3);
    expect((g.card, g.left, g.score), ('', g.level.moves, 0));

    await t.tap(find.bySemanticsLabel('Тохиргоо'));
    await wait(t, .6);
    expect(g.card, 'pause');
    await t.tap(find.text('Чичиргээ'));
    await wait(t, .3);
    expect(s.c.buzz, isFalse);
    await t.tap(find.text('Үеүд рүү буцах'));
    await wait(t, .5);
    expect(find.byType(MatchGame), findsNothing);
    await t.tap(find.bySemanticsLabel('Тоглоомоос гарах'));
    await wait(t, .5);
    expect(find.text('Хооллох'), findsOneWidget);
    await end(t);
  });

  for (final z in const [Size(320, 568), Size(360, 640), Size(1280, 800), Size(844, 390)]) {
    testWidgets('everything fits on ${z.width.toInt()} x ${z.height.toInt()}', (t) async {
      await start(t, z);
      for (final m in ['Хооллох', 'Угаах', 'Хувцас', 'Тоглох']) {
        await t.tap(find.text(m).last);
        await wait(t, m == 'Хувцас' ? 1.6 : .5);
        expect(t.takeException(), isNull);
        if (m != 'Хувцас') continue;
        for (final kind in ['Шил', 'Хүзүү', 'Хувцас']) {
          await t.tap(find.text(kind).first);
          await wait(t, .3);
          expect(t.takeException(), isNull);
        }
      }
      for (final name in ['Амттан\nбарих', 'Ижлийг\nнийлүүлэх']) {
        await t.tap(find.text(name));
        await wait(t, 1);
        expect(t.takeException(), isNull);
        if (name.startsWith('И')) {
          await t.tap(find.text('1'));
          await wait(t, .7);
          await t.ensureVisible(find.text('Эхлэх'));
          await t.tap(find.text('Эхлэх'));
          await wait(t, .5);
          expect(t.takeException(), isNull);
          final MatchGameState g = t.state(find.byType(MatchGame));
          expect(g.hud.overlaps(g.box), isFalse);
          expect(g.cell, greaterThan(28));
          expect((Offset.zero & z).contains(g.box.bottomRight) && (Offset.zero & z).contains(g.box.topLeft) && (Offset.zero & z).contains(g.hud.bottomRight), isTrue);
          for (final card in ['won', 'lost', 'pause']) {
            g.card = card;
            t.element(find.byType(MatchGame)).markNeedsBuild();
            await wait(t, .6);
            expect(t.takeException(), isNull);
          }
          g.widget.onMap();
          await wait(t, .5);
        }
        await t.tap(find.bySemanticsLabel('Тоглоомоос гарах'));
        await wait(t, .5);
      }
      await end(t);
    });
  }

  test('the key of the saved puppy', () => expect(Care.keyFor('a'), 'zoomies.care.v1.a'));
}

Future<void> wait(WidgetTester t, double s) async {
  for (var i = 0; i < s * 60; i++) {
    await t.pump(const Duration(microseconds: 16667));
  }
}

/// lets the toasts go and closes the game
Future<void> end(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 5));
}
