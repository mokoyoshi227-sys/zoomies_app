import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:zoomies/care_levels.dart';
import 'package:zoomies/care_match.dart';

/// a board from letters, one string for each row; capitals are power pieces
MatchBoard board(List<String> rows) {
  final b = MatchBoard(Random(1));
  for (var i = 0; i < b.at.length; i++) {
    final c = rows[i ~/ MatchBoard.cols][i % MatchBoard.cols], low = c.toLowerCase();
    b.at[i]!
      ..kind = low.codeUnitAt(0) - 97
      ..power = c != low;
  }
  return b;
}

const quiet = ['abcdefa', 'cdefabc', 'efabcde', 'abcdefa', 'cdefabc', 'efabcde', 'abcdefa', 'cdefabc', 'efabcde'];
List<String> withTop(String a, [String? b]) => [a, b ?? quiet[1], ...quiet.skip(2)];

void main() {
  test('a new board has no lines yet, and a move to make', () {
    for (var s = 0; s < 200; s++) {
      final b = MatchBoard(Random(s));
      expect(b.clear(), isNull);
      expect(b.hint(), isNotNull);
    }
  });

  test('three alike go; a swap that makes no line is refused', () {
    final b = board(withTop('aabacde', 'cdbefac'));
    expect(b.canSwap(2, 3), isTrue);
    expect(b.canSwap(5, 6), isFalse);
    expect(b.canSwap(0, 2), isFalse); // not neighbours
    b.swap(2, 3);
    final r = b.clear(moved: (2, 3))!;
    expect((r.gone.length, r.made.length, r.points), (3, 0, 30));
    b.fall();
    expect(b.at.every((p) => p != null), isTrue);
  });

  test('four in a line leave a power piece where the finger was', () {
    final b = board(withTop('aaaadef'));
    final r = b.clear(moved: (1, 8))!;
    expect(r.gone.length, 3);
    expect(r.made, [1]);
    expect(b.at[1]!.power, isTrue);
  });

  test('two crossing lines leave it at the crossing', () {
    final b = board(['aaabcde', 'adefbcd', 'acbdefc', ...quiet.skip(3)]);
    final r = b.clear()!;
    expect(r.made, [0]);
  });

  test('a power piece takes its row and its column', () {
    final b = board(withTop('Aaabcde'));
    final r = b.clear(chain: 2)!;
    expect(r.gone.length, MatchBoard.cols + MatchBoard.rows - 1);
    expect(r.points, (MatchBoard.cols + MatchBoard.rows - 1) * 20);
  });

  test('a whole round: never stuck, never a gap', () {
    var sum = 0;
    for (var s = 0; s < 200; s++) {
      final r = Random(s), b = MatchBoard(r);
      for (var move = 0; move < 25; move++) {
        final all = [for (var i = 0; i < b.at.length; i++) for (final j in [i + 1, i + 7]) if (j < b.at.length && b.canSwap(i, j)) (i, j)];
        final m = all[r.nextInt(all.length)];
        b.swap(m.$1, m.$2);
        for (var chain = 1;; chain++) {
          final x = b.clear(moved: chain == 1 ? m : null, chain: chain);
          if (x == null) break;
          sum += x.points;
          b.fall();
          expect(b.at.every((p) => p != null), isTrue);
        }
        b.shuffle();
        expect(b.hint(), isNotNull);
      }
    }
    // ignore: avoid_print
    print('average ${sum ~/ 200}');
  });

  test('ice loses a layer when what lies on it goes', () {
    final b = board(withTop('aaabcde'))..ice.addAll({0: 1, 1: 2, 3: 1});
    expect(b.clear()!.cracked, unorderedEquals([0, 1]));
    expect(b.ice, {1: 1, 3: 1});
  });

  test('every level makes sense', () {
    for (var n = 1; n <= MatchLevel.count; n++) {
      final l = MatchLevel(n);
      expect(l.n, n);
      expect(l.goals.length, inInclusiveRange(1, 3));
      expect({for (final g in l.goals) g.$1}.length, l.goals.length);
      for (final (kind, many) in l.goals) {
        expect(many, greaterThan(0));
        if (kind != iceGoal) expect(l.use, contains(kind));
      }
      expect(l.ice.isNotEmpty, l.goals.any((g) => g.$1 == iceGoal));
      expect(l.ice.keys.every((i) => i >= 0 && i < MatchBoard.cols * MatchBoard.rows), isTrue);
      expect(l.moves, inInclusiveRange(12, 40));
      expect(l.marks[0] < l.marks[1] && l.marks[1] < l.marks[2], isTrue);
      expect((l.starsFor(0), l.starsFor(l.marks[1]), l.starsFor(l.marks[2])), (1, 2, 3));
    }
  });

  test('every level can be passed', () {
    for (var n = 1; n <= MatchLevel.count; n++) {
      final l = MatchLevel(n);
      var won = false;
      for (var s = 0; s < 60 && !won; s++) {
        final r = Random(s), b = MatchBoard(r, use: l.use, ice: l.ice), t = Tally(l);
        for (var move = 0; move < l.moves && !t.done; move++) {
          final all = [for (var i = 0; i < b.at.length; i++) for (final j in [i + 1, i + 7]) if (j < b.at.length && b.canSwap(i, j)) (i, j)];
          int worth((int, int) m) => [m.$1, m.$2].where((i) => t.goal(b.at[i]!.kind) >= 0).length * 2 + [m.$1, m.$2].where(b.ice.containsKey).length * 3;
          final m = (all..shuffle(r)).reduce((a, b) => worth(b) > worth(a) ? b : a);
          b.swap(m.$1, m.$2);
          for (var chain = 1;; chain++) {
            final x = b.clear(moved: chain == 1 ? m : null, chain: chain);
            if (x == null) break;
            t.take(x);
            b.fall();
          }
          b.shuffle();
        }
        won = t.done;
      }
      expect(won, isTrue, reason: 'level $n');
    }
  });

  test('a board with no move left is laid out anew', () {
    final b = board(quiet);
    if (b.hint() == null) expect(b.shuffle(), isTrue);
    expect(b.hint(), isNotNull);
    expect(b.clear(), isNull);
  });
}
