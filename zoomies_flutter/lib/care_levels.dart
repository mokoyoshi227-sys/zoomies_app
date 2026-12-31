import 'care_match.dart';

/// the goal "melt the ice", next to the six kinds of pieces
const iceGoal = 6;

/// One level of the matching game: what has to be collected, and in how many moves. The goals follow from the number
/// of the level; the moves and the scores for the stars were measured by playing each level a few hundred times.
class MatchLevel {
  MatchLevel._(this.n, this.use, this.goals, this.ice, this.moves, this.marks);
  factory MatchLevel(int n) {
    int mix(int k) => ((n * 7919 + k * 104729) ^ (n * 31 + k)) % 10007;
    // five kinds are easier than six
    final use = [for (var k = 0; k < 6; k++) if (n > 12 || k != n % 6) k];
    final kinds = [...use], picked = <int>[];
    final icy = n >= 5 && n % 5 != 1 && (n % 5 == 0 || n % 5 == 3 || n > 60);
    final many = (n < 3 ? 1 : n < 9 ? 2 : 3) - (icy ? 1 : 0);
    for (var g = 0; g < many; g++) {
      picked.add(kinds.removeAt(mix(g) % kinds.length));
    }
    final ice = icy ? _ice(n, mix(9)) : <int, int>{};
    final goals = [
      for (final (g, k) in picked.indexed) (k, 10 + n ~/ 7 + (many == 1 ? 4 : 0) + (n > 2 && n < 13 ? 5 : 0) + mix(20 + g) % 5),
      if (icy) (iceGoal, ice.values.fold(0, (a, b) => a + b)),
    ];
    final m = measured[n - 1];
    return MatchLevel._(n, use, goals, ice, m.$1, [m.$2, m.$3, m.$4]);
  }

  /// where the ice lies: always the same on the left and on the right
  static Map<int, int> _ice(int n, int mix) {
    const c = MatchBoard.cols, r = MatchBoard.rows;
    final shape = mix % 6, deep = n > 30;
    bool on(int x, int y) => switch (shape) {
          0 => y >= r - 2 && x >= 1,
          1 => x >= 1 && x <= 2 && y >= 3 && y <= 5,
          2 => x >= 2 && y >= 3 && y <= 5,
          3 => x + (y - 4).abs() == 3 || x == 3 && y == 4,
          4 => x == 3 && y > 1 || y == 4,
          _ => (x + y).isEven && y >= 2 && y <= 6,
        };
    return {
      for (var y = 0; y < r; y++)
        for (var x = 0; x < c; x++)
          if (on(x > 3 ? 6 - x : x, y)) y * c + x: deep && x == 3 ? 2 : 1,
    };
  }

  static int get count => measured.length;

  final int n;
  final List<int> use;
  final List<(int, int)> goals; // the kind, and how many of it
  final Map<int, int> ice;
  final int moves;
  final List<int> marks; // the scores for one, two and three stars

  /// each move left over at the end
  static const spare = 60;

  int starsFor(int score) => 1 + (score >= marks[1] ? 1 : 0) + (score >= marks[2] ? 1 : 0);
}

/// what is still to be collected in a level
class Tally {
  Tally(this.level) : left = [for (final g in level.goals) g.$2];
  final MatchLevel level;
  final List<int> left;
  bool get done => left.every((n) => n == 0);

  /// the number of the goal this kind counts for, while it is not reached; -1: none
  int goal(int kind) {
    final i = level.goals.indexWhere((g) => g.$1 == kind);
    return i >= 0 && left[i] > 0 ? i : -1;
  }

  void take(Burst b) {
    void one(int kind) {
      final i = goal(kind);
      if (i >= 0) left[i]--;
    }

    for (final (_, p) in b.gone) {
      one(p.kind);
    }
    for (var n = b.cracked.length; n > 0; n--) {
      one(iceGoal);
    }
  }
}

/// moves, and the scores for one, two and three stars
const measured = <(int, int, int, int)>[
  (16, 1050, 1700, 2250), (18, 1150, 1700, 2550), (19, 1600, 2200, 3200), (18, 1450, 2250, 3150), (20, 1800, 2600, 3850),
  (17, 1500, 2100, 2850), (17, 1550, 2350, 3300), (28, 2450, 3550, 5050), (18, 1700, 2350, 3450), (19, 1500, 2350, 3350),
  (16, 1350, 2050, 2950), (17, 1350, 2050, 2900), (40, 2600, 3500, 4450), (21, 1150, 1650, 2250), (36, 2300, 3000, 3900),
  (21, 1200, 1800, 2300), (21, 1250, 1750, 2400), (23, 1350, 1950, 2550), (21, 1200, 1800, 2250), (36, 2300, 3050, 3800),
  (21, 1350, 1800, 2300), (19, 1150, 1700, 2250), (23, 1300, 1950, 2700), (21, 1300, 1850, 2450), (40, 2650, 3500, 4450),
  (20, 1200, 1950, 2500), (20, 1200, 1750, 2250), (30, 1950, 2500, 3200), (20, 1300, 1850, 2500), (37, 2550, 3350, 4300),
  (20, 1400, 1850, 2300), (23, 1400, 2000, 2600), (38, 2400, 3400, 4250), (22, 1450, 2050, 2850), (36, 2500, 3200, 4200),
  (21, 1450, 2000, 2650), (22, 1500, 2050, 2650), (36, 2400, 3300, 4150), (22, 1350, 2050, 2600), (35, 2350, 3150, 4050),
  (21, 1450, 1900, 2550), (22, 1550, 2100, 2700), (37, 2550, 3450, 4350), (22, 1450, 2050, 2700), (34, 2300, 3100, 4100),
  (22, 1450, 2050, 2650), (24, 1650, 2250, 2950), (21, 1450, 2050, 2650), (23, 1700, 2400, 2950), (34, 2200, 3350, 4300),
  (21, 1550, 2100, 2950), (21, 1350, 2100, 2950), (32, 2000, 2900, 3850), (23, 1600, 2250, 2850), (23, 1500, 2100, 2800),
  (25, 1700, 2500, 3150), (22, 1500, 2200, 2800), (28, 1850, 2800, 3650), (23, 1650, 2150, 2700), (24, 1550, 2250, 2850),
  (22, 1750, 2300, 2850), (34, 2450, 3150, 4050), (31, 2050, 2800, 3650), (22, 1700, 2400, 2900), (24, 1700, 2450, 3200),
  (23, 1700, 2400, 3150), (23, 1650, 2450, 3100), (32, 2150, 3050, 4050), (22, 1650, 2250, 2850), (29, 2150, 2950, 3800),
  (24, 2000, 2550, 3450), (29, 2000, 2850, 3850), (22, 1600, 2250, 3000), (30, 2250, 2950, 3850), (23, 1600, 2350, 3150),
  (24, 2000, 2500, 3350), (31, 2350, 2950, 3950), (22, 1650, 2300, 3100), (29, 2100, 2850, 3550), (23, 1850, 2400, 3150),
  (23, 1650, 2550, 3100), (21, 1650, 2200, 3000), (32, 2450, 3150, 4100), (23, 1900, 2450, 3200), (31, 2400, 3200, 4200),
  (26, 2150, 2750, 3500), (26, 2000, 2700, 3350), (28, 2350, 2900, 3850), (23, 1800, 2500, 3250), (30, 2050, 3150, 3900),
  (25, 2050, 2700, 3400), (23, 2050, 2550, 3200), (26, 2150, 2850, 3700), (25, 2000, 2700, 3350), (24, 2050, 2650, 3300),
  (28, 2150, 2950, 3550), (28, 2300, 3000, 3850), (30, 2300, 3100, 3800), (31, 2250, 3050, 3800), (24, 1950, 2600, 3550),
];
