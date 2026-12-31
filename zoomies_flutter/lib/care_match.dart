import 'dart:math';

/// a piece on the board of the matching game; [x], [y]: where it is drawn just now, in cells
class Piece {
  Piece(this.kind, this.x, this.y);
  int kind;

  /// made from four or more in a row: when it goes, it takes its whole row and column along
  bool power = false;
  double x, y, v = 0;
}

/// what one step of clearing did
class Burst {
  final gone = <(int, Piece)>[];
  final made = <int>[]; // places of new power pieces
  final blasts = <int>[]; // places where a power piece went off
  final cracked = <int>[]; // places that lost a layer of ice
  int points = 0;
}

/// The rules of the matching game, with no picture: neighbours change places, three or more alike in a line go,
/// what is above falls down and new ones come from the top. There is always a move left.
class MatchBoard {
  MatchBoard(this.rnd, {this.use = const [0, 1, 2, 3, 4, 5], Map<int, int> ice = const {}}) : ice = {...ice} {
    _fresh();
  }
  static const cols = 7, rows = 9;

  /// the kinds that come up on this board
  final List<int> use;

  /// Places under ice, and how many layers of it. A piece under ice moves like any other; one that goes there takes
  /// a layer along.
  final Map<int, int> ice;
  final Random rnd;
  late List<Piece?> at;

  static int cell(int x, int y) => y * cols + x;
  static bool near(int a, int b) => (a % cols - b % cols).abs() + (a ~/ cols - b ~/ cols).abs() == 1;

  int _kindNew() => use[rnd.nextInt(use.length)];

  void _fresh() {
    do {
      at = [for (var i = 0; i < cols * rows; i++) Piece(_kindNew(), (i % cols).toDouble(), (i ~/ cols).toDouble())];
      for (var i = 0; i < at.length; i++) {
        while (_inRun(i, before: true)) {
          at[i]!.kind = _kindNew();
        }
      }
    } while (hint() == null);
  }

  int? _kind(int x, int y) => x < 0 || y < 0 || x >= cols || y >= rows ? null : at[cell(x, y)]?.kind;

  /// is this piece in a line of three or more? [before]: looks only at what is to the left and above
  bool _inRun(int i, {bool before = false}) {
    final x = i % cols, y = i ~/ cols, k = _kind(x, y);
    if (k == null) return false;
    for (final (dx, dy) in const [(1, 0), (0, 1)]) {
      var n = 1;
      for (var s = 1; _kind(x - dx * s, y - dy * s) == k; s++) {
        n++;
      }
      for (var s = 1; !before && _kind(x + dx * s, y + dy * s) == k; s++) {
        n++;
      }
      if (n >= 3) return true;
    }
    return false;
  }

  void swap(int a, int b) {
    final p = at[a];
    at[a] = at[b];
    at[b] = p;
  }

  bool canSwap(int a, int b) {
    if (!near(a, b)) return false;
    swap(a, b);
    final ok = _inRun(a) || _inRun(b);
    swap(a, b);
    return ok;
  }

  /// a move that can be made; null: none is left
  (int, int)? hint() {
    for (var i = 0; i < cols * rows; i++) {
      if (i % cols < cols - 1 && canSwap(i, i + 1)) return (i, i + 1);
      if (i ~/ cols < rows - 1 && canSwap(i, i + cols)) return (i, i + cols);
    }
    return null;
  }

  List<List<int>> _runs() {
    final out = <List<int>>[];
    void line(Iterable<int> cells) {
      var run = <int>[];
      for (final i in cells) {
        if (run.isNotEmpty && at[i]?.kind != null && at[i]!.kind == at[run.last]!.kind) {
          run.add(i);
        } else {
          if (run.length >= 3) out.add(run);
          run = at[i] == null ? [] : [i];
        }
      }
      if (run.length >= 3) out.add(run);
    }

    for (var y = 0; y < rows; y++) {
      line([for (var x = 0; x < cols; x++) cell(x, y)]);
    }
    for (var x = 0; x < cols; x++) {
      line([for (var y = 0; y < rows; y++) cell(x, y)]);
    }
    return out;
  }

  /// Takes away every line there is; null: there is none. [moved]: the two places just swapped, where a power piece
  /// would appear. [chain]: 1 for the player's own move, then 2, 3 … for what falls into place after it.
  Burst? clear({(int, int)? moved, int chain = 1}) {
    final runs = _runs();
    if (runs.isEmpty) return null;
    final b = Burst(), hit = <int>{for (final r in runs) ...r}, keep = <int>{};
    for (final (n, r) in runs.indexed) {
      for (final o in runs.skip(n + 1)) {
        keep.addAll(r.where(o.contains)); // two lines crossing
      }
    }
    for (final r in runs) {
      if (r.length < 4 || r.any(keep.contains)) continue;
      keep.add(moved != null && r.contains(moved.$1) ? moved.$1 : moved != null && r.contains(moved.$2) ? moved.$2 : r[r.length ~/ 2]);
    }
    final queue = [for (final i in hit) if (at[i]!.power) i];
    while (queue.isNotEmpty) {
      final i = queue.removeLast();
      if (b.blasts.contains(i)) continue;
      b.blasts.add(i);
      for (final j in [for (var x = 0; x < cols; x++) cell(x, i ~/ cols), for (var y = 0; y < rows; y++) cell(i % cols, y)]) {
        if (at[j] == null) continue;
        hit.add(j);
        if (at[j]!.power) queue.add(j);
      }
    }
    for (final i in hit) {
      final layers = ice[i] ?? 0;
      if (layers > 0) {
        b.cracked.add(i);
        layers == 1 ? ice.remove(i) : ice[i] = layers - 1;
      }
      if (keep.contains(i)) {
        at[i]!.power = true;
        b.made.add(i);
      } else {
        b.gone.add((i, at[i]!));
        at[i] = null;
      }
    }
    b.points = hit.length * 10 * chain;
    return b;
  }

  /// what is above the gaps falls down, and new pieces come in from over the top
  void fall() {
    for (var x = 0; x < cols; x++) {
      var to = rows - 1;
      for (var y = rows - 1; y >= 0; y--) {
        final p = at[cell(x, y)];
        if (p == null) continue;
        at[cell(x, y)] = null;
        at[cell(x, to--)] = p;
      }
      for (var up = 1; to >= 0; up++) {
        at[cell(x, to--)] = Piece(_kindNew(), x.toDouble(), -up.toDouble());
      }
    }
  }

  /// no move is left: the same pieces, laid out anew. False: there was no need.
  bool shuffle() {
    if (hint() != null) return false;
    do {
      at.shuffle(rnd);
      for (var n = 0; n < 60 && _runs().isNotEmpty; n++) {
        for (final r in _runs()) {
          at[r[1]]!.kind = _kindNew();
        }
      }
    } while (_runs().isNotEmpty || hint() == null);
    return true;
  }
}
