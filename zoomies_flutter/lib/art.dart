// Drawings shared by many screens: the peeking dog and cat, the product illustrations and the paw mark.

String pawMark(String c) =>
    '<ellipse cx="60" cy="58" rx="7" ry="6" fill="$c"/><circle cx="51.5" cy="50.5" r="3" fill="$c"/><circle cx="57" cy="46" r="3" fill="$c"/><circle cx="63" cy="46" r="3" fill="$c"/><circle cx="68.5" cy="50.5" r="3" fill="$c"/>';

String pawSvg([String c = '#0F4C17']) => '<svg viewBox="36 32 48 34" xmlns="http://www.w3.org/2000/svg">${pawMark(c)}</svg>';

String _paws(String fill, String line) =>
    '<g><ellipse cx="100" cy="206" rx="30" ry="18" fill="$fill"/><path d="M89 213v8M100 214v9M111 213v8" stroke="$line" stroke-width="3" stroke-linecap="round"/></g>'
    '<g><ellipse cx="200" cy="206" rx="30" ry="18" fill="$fill"/><path d="M189 213v8M200 214v9M211 213v8" stroke="$line" stroke-width="3" stroke-linecap="round"/></g>';

/// One peeking head split into layers (back to front) on the same 300x200 canvas, so the ears can
/// wiggle, the eyes blink and a tear roll on their own. Ear pivots and the eye line are in canvas units.
typedef HeadLayers = ({String back, String earL, String earR, String face, String eyes, String? tear, double eyeY, double earLx, double earRx, double earY});

String _svg(String body) => '<svg viewBox="0 0 300 200" xmlns="http://www.w3.org/2000/svg">$body</svg>';

/// The dog peeking over a ledge (y = 200); the paws are drawn separately so the head can rise on its own.
HeadLayers dogHead({bool sad = false}) {
  final brows = sad
      ? '<path d="M104 106 Q118 99 131 92 M169 92 Q182 99 196 106" stroke="#B7742C" stroke-width="4.5" fill="none" stroke-linecap="round"/>'
      : '<path d="M104 98 Q117 89 131 96 M169 96 Q183 89 196 98" stroke="#B7742C" stroke-width="4.5" fill="none" stroke-linecap="round"/>';
  final eyes = sad
      ? '<ellipse cx="120" cy="124" rx="11" ry="11.5" fill="#2A1708"/><ellipse cx="180" cy="124" rx="11" ry="11.5" fill="#2A1708"/>'
          '<path d="M107 121 Q120 112 133 121 L133 110 L107 110Z M167 121 Q180 112 193 121 L193 110 L167 110Z" fill="#E8AE5E"/>'
          '<circle cx="117" cy="129" r="3.4" fill="#fff"/><circle cx="177" cy="129" r="3.4" fill="#fff"/>'
      : '<ellipse cx="120" cy="120" rx="11.5" ry="12.5" fill="#2A1708"/><ellipse cx="180" cy="120" rx="11.5" ry="12.5" fill="#2A1708"/>'
          '<circle cx="124.5" cy="115" r="4.2" fill="#fff"/><circle cx="184.5" cy="115" r="4.2" fill="#fff"/>';
  final mouth = sad
      ? '<path d="M135 146 Q150 137 165 146 Q165 159 150 163 Q135 159 135 146Z" fill="#2A1708"/>'
          '<ellipse cx="145" cy="146" rx="5" ry="2.4" fill="#fff" opacity=".45"/>'
          '<path d="M150 163 V170 M134 182 Q150 168 166 182" stroke="#2A1708" stroke-width="3" fill="none" stroke-linecap="round"/>'
      : '<ellipse cx="101" cy="150" rx="11" ry="6.5" fill="#F28C6B" opacity=".35"/><ellipse cx="199" cy="150" rx="11" ry="6.5" fill="#F28C6B" opacity=".35"/>'
          '<path d="M135 146 Q150 137 165 146 Q165 159 150 163 Q135 159 135 146Z" fill="#2A1708"/>'
          '<ellipse cx="145" cy="146" rx="5" ry="2.4" fill="#fff" opacity=".45"/>'
          '<path d="M143 174 Q150 194 157 174 Z" fill="#F07A8A"/>'
          '<path d="M150 163 V171 M150 171 Q140 181 130 173 M150 171 Q160 181 170 173" stroke="#2A1708" stroke-width="3" fill="none" stroke-linecap="round"/>';
  return (
    back: _svg('<ellipse cx="150" cy="240" rx="96" ry="72" fill="#DE9D4C"/>'),
    earL: _svg('<path d="M94 76 C60 78 46 128 56 174 C62 196 86 198 96 178 C104 150 110 108 110 86 Z" fill="#B7742C"/>'),
    earR: _svg('<path d="M206 76 C240 78 254 128 244 174 C238 196 214 198 204 178 C196 150 190 108 190 86 Z" fill="#B7742C"/>'),
    face: _svg('<path d="M150 40 C202 40 222 82 220 124 C218 170 190 198 150 198 C110 198 82 170 80 124 C78 82 98 40 150 40 Z" fill="#E8AE5E"/>'
        '<path d="M150 58 C138 58 134 92 140 124 L160 124 C166 92 162 58 150 58 Z" fill="#F4CC8E" opacity=".75"/>'
        '<ellipse cx="150" cy="162" rx="44" ry="32" fill="#F7DBA9"/>$brows$mouth'),
    eyes: _svg(eyes),
    tear: sad ? _svg('<path d="M112 138 Q108 146 112 150 Q116 146 112 138Z" fill="#7CC4F0"/>') : null,
    eyeY: sad ? 122.0 : 120.0,
    earLx: 78.5,
    earRx: 221.5,
    earY: 85.6,
  );
}

String dogPawsSvg() => '<svg viewBox="0 170 300 60" xmlns="http://www.w3.org/2000/svg">${_paws('#E8AE5E', '#B7742C')}</svg>';

HeadLayers catHead() => (
      back: _svg('<ellipse cx="150" cy="240" rx="92" ry="66" fill="#EE9A44"/>'),
      earL: _svg('<path d="M80 104 L90 26 L142 70 Z" fill="#EE9A44"/><path d="M92 92 L97 46 L128 72 Z" fill="#F7B8B0"/>'),
      earR: _svg('<path d="M220 104 L210 26 L158 70 Z" fill="#EE9A44"/><path d="M208 92 L203 46 L172 72 Z" fill="#F7B8B0"/>'),
      face: _svg('<ellipse cx="150" cy="134" rx="84" ry="68" fill="#F2A651"/>'
          '<path d="M150 70 V94 M134 73 L138 92 M166 73 L162 92 M70 124 H90 M72 140 H90 M230 124 H210 M228 140 H210" stroke="#CF7526" stroke-width="5" stroke-linecap="round"/>'
          '<ellipse cx="137" cy="164" rx="17" ry="13" fill="#FFF1DE"/><ellipse cx="163" cy="164" rx="17" ry="13" fill="#FFF1DE"/>'
          '<path d="M142 151 H158 L150 160 Z" fill="#F27C8D" stroke="#F27C8D" stroke-width="3" stroke-linejoin="round"/>'
          '<path d="M150 160 V165 M150 165 Q143 173 136 167 M150 165 Q157 173 164 167" stroke="#3A2414" stroke-width="2.6" fill="none" stroke-linecap="round"/>'
          '<path d="M122 162 L80 154 M122 168 L82 172 M178 162 L220 154 M178 168 L218 172" stroke="#fff" stroke-width="2" stroke-linecap="round" opacity=".9"/>'),
      eyes: _svg('<ellipse cx="114" cy="128" rx="19" ry="20" fill="#B7D44A"/><ellipse cx="186" cy="128" rx="19" ry="20" fill="#B7D44A"/>'
          '<ellipse cx="114" cy="129" rx="6.5" ry="14" fill="#1C1C14"/><ellipse cx="186" cy="129" rx="6.5" ry="14" fill="#1C1C14"/>'
          '<circle cx="120" cy="120" r="5" fill="#fff"/><circle cx="192" cy="120" r="5" fill="#fff"/>'),
      tear: null,
      eyeY: 128.0,
      earLx: 111.0,
      earRx: 189.0,
      earY: 32.2,
    );

String catPawsSvg() => '<svg viewBox="0 170 300 60" xmlns="http://www.w3.org/2000/svg">${_paws('#F6B567', '#CF7526')}</svg>';

/* ---------- product art ---------- */
const _shadow = '<ellipse cx="60" cy="92" rx="40" ry="5" fill="#0F4C17" opacity=".1"/>';

String _bowl(String c1, String c2, bool face) =>
    '$_shadow<path d="M12 42 Q16 86 60 88 Q104 86 108 42 Z" fill="$c1"/><ellipse cx="60" cy="42" rx="48" ry="12" fill="$c2"/><ellipse cx="60" cy="43" rx="38" ry="7.5" fill="#000" opacity=".1"/><circle cx="50" cy="42" r="4" fill="#A0622D"/><circle cx="60" cy="40" r="4" fill="#B7742C"/><circle cx="70" cy="43" r="4" fill="#A0622D"/><circle cx="56" cy="45" r="3.5" fill="#8B5224"/>'
    '${face ? '<path d="M44 60 q4 4 8 0 M68 60 q4 4 8 0" stroke="#3A2414" stroke-width="2.4" fill="none" stroke-linecap="round"/><path d="M57 66 l3 3 3-3" stroke="#3A2414" stroke-width="2.2" fill="none" stroke-linecap="round" stroke-linejoin="round"/><path d="M38 66 h-12 M38 70 l-11 4 M82 66 h12 M82 70 l11 4" stroke="#3A2414" stroke-width="1.6" stroke-linecap="round"/>' : ''}';

String _bag(String c, String p) =>
    '$_shadow<path d="M30 20 L90 20 L95 88 Q60 93 25 88 Z" fill="$c"/><path d="M30 20 l5 -6 5 6 5 -6 5 6 5 -6 5 6 5 -6 5 6 5 -6 5 6 5 -6 5 6z" fill="$c"/><rect x="30" y="20" width="60" height="7" fill="#000" opacity=".15"/><circle cx="60" cy="54" r="18" fill="#fff"/>${pawMark(p)}<rect x="42" y="78" width="36" height="5" rx="2.5" fill="#fff" opacity=".55"/>';

const _mouse =
    '$_shadow<path d="M88 70 q20 0 24 -18" stroke="#E2574C" stroke-width="3.5" fill="none" stroke-linecap="round"/><ellipse cx="58" cy="66" rx="34" ry="22" fill="#2E8B57"/><path d="M40 49 q6 17 0 34 M54 45 q6 21 0 42 M68 46 q6 19 0 40 M82 51 q5 15 0 30" stroke="#fff" stroke-width="5" fill="none"/><circle cx="32" cy="50" r="9" fill="#2E8B57"/><circle cx="32" cy="50" r="5" fill="#F7B8B0"/><circle cx="29" cy="64" r="3" fill="#0E2E12"/><circle cx="24" cy="71" r="3.2" fill="#F27C8D"/>';
const _rope =
    '$_shadow<rect x="24" y="44" width="72" height="15" rx="7.5" fill="#E9C46A"/><path d="M34 44 l-6 15 M44 44 l-6 15 M54 44 l-6 15 M64 44 l-6 15 M74 44 l-6 15 M84 44 l-6 15 M94 44 l-6 15" stroke="#C99A2E" stroke-width="2.4"/><circle cx="24" cy="51.5" r="15" fill="#2F8FD0"/><circle cx="96" cy="51.5" r="15" fill="#F26B12"/><path d="M10 64 l-4 10 M15 66 l-2 11 M21 67 l0 11 M110 64 l4 10 M105 66 l2 11 M99 67 l0 11" stroke="#E9C46A" stroke-width="3" stroke-linecap="round"/>';
const _leash =
    '$_shadow<path d="M54 32 Q82 6 98 38 Q106 58 90 74" stroke="#0F4C17" stroke-width="6" fill="none" stroke-linecap="round"/><ellipse cx="89" cy="80" rx="11" ry="9" fill="none" stroke="#0F4C17" stroke-width="5"/><circle cx="44" cy="56" r="25" fill="none" stroke="#F26B12" stroke-width="10"/><rect x="38" y="25" width="13" height="10" rx="2.5" fill="#C9CED6"/><circle cx="44" cy="86" r="7.5" fill="#E7B53B"/>';
String _can(String c) =>
    '$_shadow<rect x="36" y="22" width="48" height="66" rx="7" fill="#D5DCE2"/><rect x="36" y="34" width="48" height="42" fill="$c"/><ellipse cx="60" cy="22" rx="24" ry="6" fill="#BFC8D0"/><ellipse cx="60" cy="22" rx="17" ry="3.6" fill="#AEB8C1"/><path d="M47 55 q10 -11 21 0 q-11 11 -21 0z M68 55 l8 -7 v14z" fill="#fff"/><circle cx="52" cy="53.5" r="1.5" fill="$c"/>';
const _wheel =
    '$_shadow<path d="M60 50 L40 92 M60 50 L80 92" stroke="#7C8A99" stroke-width="5" stroke-linecap="round"/><circle cx="60" cy="46" r="37" fill="#fff" stroke="#F26B12" stroke-width="7"/><g stroke="#F9C49A" stroke-width="2.4"><path d="M60 12 v68 M26 46 h68 M36 22 l48 48 M84 22 l-48 48"/></g><circle cx="60" cy="46" r="6" fill="#F26B12"/>';
const _carrot =
    '$_shadow<path d="M42 32 C34 36 34 46 42 52 L86 86 Q93 90 90 82 L58 38 C54 30 48 28 42 32Z" fill="#F7892B"/><path d="M52 50 l7 -4 M62 60 l7 -4 M72 70 l6 -3" stroke="#D96A12" stroke-width="2.4" stroke-linecap="round"/><path d="M42 32 C30 24 24 14 16 16 C22 28 30 34 40 38Z" fill="#43A047"/><path d="M46 30 C46 18 42 8 34 4 C34 16 38 26 44 34Z" fill="#66BB6A"/>';

const artKinds = {'bowl', 'bag', 'mouse', 'rope', 'leash', 'can', 'wheel', 'carrot'};

/// ['bag', '#0F4C17', '#F26B12'] → an SVG drawing
String productArt(List<dynamic>? a) {
  final x = (a == null || a.isEmpty || !artKinds.contains(a[0])) ? ['bag', '#0F4C17', '#F26B12'] : a;
  String arg(int i, String d) => x.length > i && x[i] is String ? x[i] as String : d;
  final inner = switch (x[0]) {
    'bowl' => _bowl(arg(1, '#F26B12'), arg(2, '#FF9A55'), x.length > 3 && x[3] == true),
    'bag' => _bag(arg(1, '#0F4C17'), arg(2, '#F26B12')),
    'mouse' => _mouse,
    'rope' => _rope,
    'leash' => _leash,
    'can' => _can(arg(1, '#2F8FD0')),
    'wheel' => _wheel,
    'carrot' => _carrot,
    _ => _bag('#0F4C17', '#F26B12'),
  };
  return '<svg viewBox="0 0 120 100" xmlns="http://www.w3.org/2000/svg">$inner</svg>';
}

// the order-confirmed mark: an orange circle with a white tick
const doneMark = '<svg viewBox="0 0 120 120" xmlns="http://www.w3.org/2000/svg"><circle cx="60" cy="60" r="58" fill="#F26B12"/></svg>';
