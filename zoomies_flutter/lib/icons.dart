import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'theme.dart';

/// Line icons drawn on a 24×24 grid (the same drawings as the web app).
String _s(String d, [double sw = 2]) =>
    '<svg viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg" fill="none" stroke="currentColor" stroke-width="$sw" stroke-linecap="round" stroke-linejoin="round">$d</svg>';

// filled paw print (24×24): a wide pad and four oval toes
const pawPad = 'M12 10.8c-3.7 0-7.1 5-7.1 8.3 0 2.3 1.9 2.8 3.4 2.5 1.4-.3 2.4-.8 3.7-.8s2.3.5 3.7.8c1.5.3 3.4-.2 3.4-2.5 0-3.3-3.4-8.3-7.1-8.3z';
const pawToes = [
  [9.2, 5.3, 2.3, 3.1, -6.0],
  [14.8, 5.3, 2.3, 3.1, 6.0],
  [4.2, 10.6, 2.0, 2.6, -22.0],
  [19.8, 10.6, 2.0, 2.6, 22.0],
];
const _starPath = 'M12 2.5l2.9 6.1 6.6.8-4.9 4.6 1.3 6.6L12 17.3 6.1 20.6l1.3-6.6L2.5 9.4l6.6-.8z';

final Map<String, String> icons = {
  'menu': _s('<path d="M5 8h14M5 12h9M5 16h14"/>'),
  'search': _s('<circle cx="11" cy="11" r="6.5"/><path d="M20 20l-4.2-4.2"/>'),
  'bell': _s('<path d="M6 16v-5a6 6 0 0 1 12 0v5l1.5 2h-15z"/><path d="M10 20.5a2 2 0 0 0 4 0"/>'),
  'gift': _s('<rect x="4" y="9" width="16" height="11" rx="2"/><path d="M12 9v11M4 13.5h16M12 9C10 5 6 5 6 7.5S10 9 12 9zm0 0c2-4 6-4 6-1.5S14 9 12 9z"/>'),
  'box': _s('<path d="M4 8l8-4 8 4v8l-8 4-8-4z"/><path d="M4 8l8 4 8-4M12 12v8"/>'),
  'truck': _s('<path d="M3 6h11v10H3zM14 10h4l3 3v3h-7"/><circle cx="7" cy="17.5" r="1.6"/><circle cx="17" cy="17.5" r="1.6"/>'),
  'spark': _s('<path d="M12 3l2 6 6 2-6 2-2 6-2-6-6-2 6-2z"/>'),
  'type': _s('<path d="M5 7.5V5h14v2.5M12 5v14M9 19h6"/>'),
  'textBox': _s('<rect x="3.5" y="3.5" width="17" height="17" rx="4"/><path d="M8.3 16.5L12 7.5l3.7 9M9.6 13.6h4.8"/>'),
  'alignL': _s('<path d="M4 6h16M4 12h9M4 18h13"/>'),
  'alignC': _s('<path d="M4 6h16M7.5 12h9M5.5 18h13"/>'),
  'alignR': _s('<path d="M4 6h16M11 12h9M7 18h13"/>'),
  'back': _s('<path d="M15 6l-6 6 6 6"/>'),
  'arrow':
      '<svg viewBox="0 0 512 512" xmlns="http://www.w3.org/2000/svg" fill="currentColor"><path d="M378.608,290.994C344.16,249.402,300.618,226.496,256,226.496s-88.161,22.906-122.607,64.498c-30.963,37.385-49.448,84.501-49.448,126.035c0,20.176,6.168,35.544,18.332,45.679c12.006,10.004,27.857,13.388,45.541,13.387c18.817,0,39.711-3.832,60.24-7.598c17.939-3.291,34.883-6.399,47.943-6.399c11.272,0,27.165,2.95,43.988,6.073c39.317,7.3,83.881,15.572,109.624-5.832c12.238-10.175,18.443-25.420,18.443-45.310C428.057,375.495,409.572,328.379,378.608,290.994z"/><path d="M382.13,65.146c-12.604-18.583-30.652-29.24-49.517-29.24c-18.866,0-36.913,10.658-49.517,29.24c-11.578,17.071-17.955,39.489-17.955,63.125c0,23.636,6.376,46.054,17.955,63.125c12.604,18.582,30.652,29.24,49.517,29.24c18.866,0,36.913-10.658,49.517-29.24c11.578-17.071,17.955-39.489,17.955-63.125C400.085,104.635,393.709,82.216,382.13,65.146z"/><path d="M228.905,65.145c-12.604-18.583-30.651-29.24-49.517-29.24s-36.914,10.658-49.517,29.24c-11.578,17.071-17.955,39.489-17.955,63.125s6.376,46.054,17.955,63.125c12.604,18.583,30.651,29.241,49.517,29.241s36.913-10.658,49.517-29.241c11.578-17.071,17.955-39.488,17.955-63.125C246.859,104.634,240.483,82.215,228.905,65.145z"/><path d="M509.019,210.133c-5.081-17.284-15.972-29.843-30.665-35.362c-11.824-4.441-25.171-3.688-37.583,2.121c-17.105,8.004-31.086,24.532-38.356,45.345c-5.941,17.008-6.682,34.985-2.085,50.622c5.081,17.284,15.972,29.843,30.666,35.362c5.085,1.910,10.450,2.859,15.902,2.859c7.227,0,14.607-1.669,21.682-4.980c17.105-8.004,31.086-24.532,38.356-45.344v-0.001C512.876,243.748,513.617,225.770,509.019,210.133z"/><path d="M109.587,222.235c-7.271-20.813-21.252-37.340-38.356-45.344c-12.413-5.809-25.761-6.561-37.584-2.121c-14.694,5.520-25.585,18.079-30.666,35.362c-4.597,15.637-3.856,33.615,2.085,50.622v0.001c7.272,20.813,21.252,37.340,38.356,45.344c7.076,3.311,14.455,4.980,21.682,4.980c5.452,0,10.818-0.950,15.902-2.859c14.696-5.520,25.586-18.079,30.667-35.362C116.268,257.222,115.527,239.244,109.587,222.235z"/></svg>',
  'cart': _s('<path d="M3 4h2l2.2 10.2a1.5 1.5 0 0 0 1.5 1.2h8.6a1.5 1.5 0 0 0 1.5-1.1L20.5 8H6.2"/><circle cx="9.5" cy="19.5" r="1.2"/><circle cx="17" cy="19.5" r="1.2"/>', 1.9),
  'home': _s('<path d="M4 11l8-7 8 7v8a1 1 0 0 1-1 1h-4v-6h-6v6H5a1 1 0 0 1-1-1z"/>'),
  'user': _s('<circle cx="12" cy="8" r="4"/><path d="M4 20c1.5-4 4.5-6 8-6s6.5 2 8 6"/>'),
  'shop': _s('<path d="M4 9l1.5-5h13L20 9"/><path d="M4 9a2.7 2.7 0 0 0 5.3 0 2.7 2.7 0 0 0 5.4 0 2.7 2.7 0 0 0 5.3 0"/><path d="M5.5 11.5V20h13v-8.5"/><path d="M10 20v-4.5h4V20"/>'),
  'camera': _s('<path d="M4 8h3l1.6-2.5h6.8L17 8h3v11H4z"/><circle cx="12" cy="13" r="3.5"/>'),
  'edit': _s('<path d="M4 20h4L19 9l-4-4L4 16z"/><path d="M13.5 6.5l4 4"/>'),
  'food': _s('<path d="M3 11h18a9 7 0 0 1-18 0z"/><path d="M8 7.5c0-1.5 1-2 1-3.5M12 7.5c0-1.5 1-2 1-3.5M16 7.5c0-1.5 1-2 1-3.5"/>'),
  'walk': _s('<circle cx="13.5" cy="4" r="2"/><path d="M8 21l3-7 3 3v4M7 12l3-4h3.5l2.5 4 3 1M11 14l-.5-4"/>'),
  'pill': _s('<path d="M10.5 3.5a4.95 4.95 0 0 1 7 7l-7 7a4.95 4.95 0 0 1-7-7z"/><path d="M7 7l7 7"/>'),
  'chev': _s('<path d="M6 9l6 6 6-6"/>', 2.4),
  'clinic': _s('<path d="M4 20.5V9.5L12 4l8 5.5v11z"/><path d="M12 10v6.5M8.75 13.25h6.5"/>'),
  'qr': _s('<rect x="4" y="4" width="6" height="6" rx="1"/><rect x="14" y="4" width="6" height="6" rx="1"/><rect x="4" y="14" width="6" height="6" rx="1"/><path d="M14 14h2.5v2.5H14zM17.5 17.5H20V20h-2.5zM14 20h1M20 14v1"/>'),
  'adopt': _s('<path d="M12 20s-7-4.4-7-10a4 4 0 0 1 7-2.6A4 4 0 0 1 19 10c0 5.6-7 10-7 10z"/><path d="M9.5 12.5l1.8 1.8 3.4-3.6"/>'),
  'cal': _s('<rect x="4" y="5.5" width="16" height="14.5" rx="2.5"/><path d="M4 10h16M8.5 3.5v4M15.5 3.5v4"/>'),
  'bowl': _s('<path d="M3.5 11h17a8.5 7 0 0 1-17 0z"/><path d="M8 7.5c0-1 1-1 1-2M12 7.5c0-1 1-1 1-2M16 7.5c0-1 1-1 1-2"/>'),
  'pin': _s('<path d="M12 21s-6.5-6-6.5-11a6.5 6.5 0 0 1 13 0c0 5-6.5 11-6.5 11z"/><circle cx="12" cy="10" r="2.3"/>'),
  'phone': _s('<path d="M5 4h4l2 5-2.5 1.5a11 11 0 0 0 5 5L15 13l5 2v4a2 2 0 0 1-2 2A16 16 0 0 1 3 6a2 2 0 0 1 2-2"/>'),
  'share': _s('<path d="M12 3.5v11M7.5 8L12 3.5 16.5 8"/><path d="M5 12.5V19a1.5 1.5 0 0 0 1.5 1.5h11A1.5 1.5 0 0 0 19 19v-6.5"/>', 2.2),
  'link': _s('<path d="M10 14a4.5 4.5 0 0 0 6.4 0l3-3a4.5 4.5 0 0 0-6.4-6.4l-1 1"/><path d="M14 10a4.5 4.5 0 0 0-6.4 0l-3 3a4.5 4.5 0 0 0 6.4 6.4l1-1"/>'),
  'image': _s('<rect x="3.5" y="4.5" width="17" height="15" rx="3"/><circle cx="9" cy="10" r="1.8"/><path d="M20.5 16l-5-5-8.5 8.5"/>'),
  'copy': _s('<rect x="8.5" y="8.5" width="12" height="12" rx="2.5"/><path d="M15.5 8.5V6a2.5 2.5 0 0 0-2.5-2.5H6A2.5 2.5 0 0 0 3.5 6v7A2.5 2.5 0 0 0 6 15.5h2.5"/>'),
  'heart': _s('<path d="M12 20s-7.5-4.6-7.5-10.2A4.3 4.3 0 0 1 12 7.2a4.3 4.3 0 0 1 7.5 2.6C19.5 15.4 12 20 12 20z"/>'),
  'syringe': _s('<g transform="rotate(135 12 12)"><path d="M2 8.5v7M2 12h4.5"/><rect x="6.5" y="9" width="10.5" height="6" rx="1.2"/><path d="M10.5 9v2.6M13.8 9v2.6M17 12h5.5"/></g>'),
  'plus': _s('<path d="M12 5v14M5 12h14"/>', 2.4),
  'minus': _s('<path d="M5 12h14"/>', 2.4),
  'lock': _s('<rect x="5" y="11" width="14" height="9.5" rx="2.8"/><path d="M8 11V8a4 4 0 0 1 8 0v3"/>', 2.4),
  'close': _s('<path d="M6 6l12 12M18 6L6 18"/>', 2.4),
  'check': _s('<path d="M5 12.5l4.5 4.5L19 7.5"/>', 3),
  'eye': _s('<path d="M2 12s3.6-7 10-7 10 7 10 7-3.6 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/>'),
  'eyeOff': _s('<path d="M2 12s3.6-7 10-7 10 7 10 7-3.6 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/><path d="M4 20L20 4"/>'),
  'star': '<svg viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg"><path d="$_starPath" fill="#899DFE" stroke="#899DFE" stroke-width="1.5" stroke-linejoin="round"/></svg>',
  // the rating star: five round points
  'starR': '<svg viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg"><path d="M8.07 7.53L10.59 2.33A1.59 1.59 0 0 1 13.41 2.33L15.93 7.53 21.63 8.32A1.59 1.59 0 0 1 22.5 10.99L18.38 14.99 19.39 20.73A1.59 1.59 0 0 1 17.09 22.35L12 19.65 6.91 22.35A1.59 1.59 0 0 1 4.61 20.73L5.62 14.99 1.5 10.99A1.59 1.59 0 0 1 2.37 8.32z" fill="currentColor"/></svg>',
  // a scalloped seal with a tick
  'verified': '<svg viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg"><g fill="currentColor"><circle cx="12" cy="12" r="8.4"/><circle cx="12" cy="4.6" r="3"/><circle cx="17.23" cy="6.77" r="3"/><circle cx="19.4" cy="12" r="3"/><circle cx="17.23" cy="17.23" r="3"/><circle cx="12" cy="19.4" r="3"/><circle cx="6.77" cy="17.23" r="3"/><circle cx="4.6" cy="12" r="3"/><circle cx="6.77" cy="6.77" r="3"/></g><path d="M8 12.3l2.8 2.8L16.2 9.4" fill="none" stroke="#FFFFFF" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/></svg>',
  'starS': '<svg viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg"><path d="$_starPath" fill="currentColor" stroke="currentColor" stroke-width="1.5" stroke-linejoin="round"/></svg>',
  'pawF':
      '<svg viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg" fill="currentColor"><path d="$pawPad"/>${pawToes.map((t) => '<ellipse cx="${t[0]}" cy="${t[1]}" rx="${t[2]}" ry="${t[3]}" transform="rotate(${t[4]} ${t[0]} ${t[1]})"/>').join()}</svg>',
  'drop': '<svg viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg"><path d="M12 2.800c3.200 4 6.300 7.400 6.300 11.200a6.300 6.300 0 0 1-12.600 0C5.700 10.200 8.800 6.800 12 2.800z" fill="currentColor"/></svg>',
  'heartF': '<svg viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg"><path d="M12 20s-7.5-4.6-7.5-10.2A4.3 4.3 0 0 1 12 7.2a4.3 4.3 0 0 1 7.5 2.6C19.5 15.4 12 20 12 20z" fill="currentColor"/></svg>',
  'paw':
      '<svg viewBox="46.5 40.5 27 27" xmlns="http://www.w3.org/2000/svg" fill="currentColor"><ellipse cx="60" cy="58" rx="7" ry="6"/><circle cx="51.5" cy="50.5" r="3"/><circle cx="57" cy="46" r="3"/><circle cx="63" cy="46" r="3"/><circle cx="68.5" cy="50.5" r="3"/></svg>',
  'dogwalk': _s(
      '<circle cx="16.5" cy="4" r="2.1" fill="currentColor" stroke="none"/><path d="M16.5 7l.4 6M16.9 13l-2.4 7.5M16.9 13l2.6 7.5M16.6 8.8l-3.3 3M16.6 8.8l2.6 3"/><path d="M13.3 11.8C11.5 13.4 9.4 14.2 7 14.3" stroke-width="1.4"/><path fill="currentColor" stroke="none" d="M1.6 13.6c0-.9.6-1.6 1.5-1.8l1.2-1.2.6 1.4c.5.3.9.8 1 1.4l.3 1.1h4.7l1.4-2 1 .7-1.1 2.1v4.9h-1.8v-2.8H6.7v2.8H4.9v-4l-.7-1.2H2.8c-.7 0-1.2-.6-1.2-1.4z"/>'),
  'clock': _s('<circle cx="12" cy="12" r="8.5"/><path d="M12 7.5V12l3 2"/>'),
  'map': _s('<path d="M9 4.5L3.5 6.5v13l5.5-2 6 2 5.5-2v-13l-5.5 2z"/><path d="M9 4.5v13M15 6.5v13"/>'),
  'nav': _s('<path d="M3.5 11L20.5 3.5 13 20.5l-2-7.5z"/>'),
  'sun': _s('<circle cx="12" cy="12" r="4.2"/><path d="M12 2.5v2.2M12 19.3v2.2M2.5 12h2.2M19.3 12h2.2M5.3 5.3l1.6 1.6M17.1 17.1l1.6 1.6M5.3 18.7l1.6-1.6M17.1 6.9l1.6-1.6"/>'),
  'game': _s('<path d="M7.5 6.5h9a5 5 0 0 1 4.9 4.1l.9 5a2.6 2.6 0 0 1-4.5 2.2L15.7 15.5H8.3l-2.1 2.3a2.6 2.6 0 0 1-4.5-2.2l.9-5a5 5 0 0 1 4.9-4.1z"/><path d="M8.3 9.3v3.4M6.6 11h3.4M14.6 11.9h.01M17 10.1h.01"/>'),
  'moon': _s('<path d="M20 14.5A8 8 0 0 1 9.5 4a8 8 0 1 0 10.5 10.5z"/>'),
  'car': _s('<path d="M3.5 16.5v-4l2.2-5.5h12.6l2.2 5.5v4z"/><path d="M3.5 12.5h17"/><circle cx="7.5" cy="16.5" r="1.8"/><circle cx="16.5" cy="16.5" r="1.8"/>'),
  'alert': _s('<path d="M12 4l9 15.5H3z"/><path d="M12 10v4.5M12 17.2v.1"/>'),
  'bank': _s('<path d="M3.5 9.5L12 4.5l8.5 5z"/><path d="M5.5 10v7.5M10 10v7.5M14 10v7.5M18.5 10v7.5M3.5 20h17"/>'),
  'tag': _s('<path d="M3.5 12.5v-8h8l9 9-8 8z"/><circle cx="8" cy="9" r="1.5"/>'),
  'download': _s('<path d="M12 4v11M7.5 10.5L12 15l4.5-4.5"/><path d="M5 19.5h14"/>'),
  'chat': _s('<path d="M12 4.5c-4.7 0-8.5 3-8.5 7 0 2.1 1.1 4 2.8 5.300L5.500 20.500l4-1.900c.8.150 1.600.200 2.500.200 4.700 0 8.500-3.100 8.500-7.300s-3.800-7-8.500-7z"/><path d="M8.500 11.700h.01M12 11.700h.01M15.500 11.700h.01"/>'),
  'send': _s('<path d="M12 19.5V5M5.5 11.500L12 5l6.500 6.500"/>', 2.6),
  'flag': _s('<path d="M6 21V4.500h11.500l-2.300 4 2.300 4H6"/>'),
  'block': _s('<circle cx="12" cy="12" r="8.5"/><path d="M6 6l12 12"/>'),
  'mail': _s('<rect x="3.5" y="5.5" width="17" height="13" rx="2.5"/><path d="M4 7l8 6 8-6"/>'),
  'scissors': _s('<circle cx="6.5" cy="7" r="2.5"/><circle cx="6.5" cy="17" r="2.5"/><path d="M8.6 8.4L20 17M8.6 15.6L20 7"/>'),
  'steth': _s('<path d="M5.5 3.5h-1v5a5 5 0 0 0 10 0v-5h-1"/><path d="M9.5 13.5v1a5 5 0 0 0 10 0V12"/><circle cx="19.5" cy="10" r="2"/>'),
  // chats
  'dots': _s('<path d="M12 5.500v.01M12 12v.01M12 18.500v.01"/>', 3.6),
  'mic': _s('<rect x="8.800" y="3" width="6.400" height="11.500" rx="3.200"/><path d="M5.500 11.500a6.500 6.500 0 0 0 13 0M12 18v3M12 6.800v1.400"/>', 1.8),
  'micOff': _s('<path d="M8.800 8.800v2.500a3.200 3.200 0 0 0 5.200 2.500M15.200 10.500V6.200a3.200 3.200 0 0 0-6.200-1.100"/><path d="M5.500 11.500a6.500 6.500 0 0 0 10.500 5.100M18.500 11.500a6.400 6.400 0 0 1-.5 2.500M12 18v3M4 4l16 16"/>', 1.8),
  'video': _s('<rect x="2.800" y="6" width="12.700" height="12" rx="3.500"/><path d="M15.500 11l5.700-3.300v8.600L15.500 13"/>', 1.8),
  'videoOff': _s('<path d="M7 6h5a3.500 3.500 0 0 1 3.500 3.500v1.500l5.700-3.300v8.600L15.500 13M15.200 16.300A3.500 3.500 0 0 1 12 18H6.300a3.500 3.500 0 0 1-3.500-3.500v-5A3.500 3.500 0 0 1 4 6.900M4 4l16 16"/>', 1.8),
  'call': _s('<path d="M5 4h4l2 5-2.500 1.500a11 11 0 0 0 5 5L15 13l5 2v4a2 2 0 0 1-2 2A16 16 0 0 1 3 6a2 2 0 0 1 2-2z"/>', 1.8),
  'hangup': '<svg viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg" fill="currentColor"><path d="M12 8.200c-3.900 0-7.400 1.200-9.700 3.300-.8.700-.9 1.800-.3 2.700l1.500 2.200c.5.700 1.400 1 2.200.7l2.900-1c.7-.3 1.200-1 1.200-1.700l-.1-1.700c.7-.2 1.500-.3 2.300-.3s1.600.1 2.300.3l-.1 1.700c0 .8.500 1.500 1.200 1.700l2.900 1c.8.300 1.700 0 2.200-.7l1.500-2.200c.6-.9.500-2-.3-2.700-2.300-2.100-5.800-3.300-9.700-3.300z"/></svg>',
  'flip': _s('<path d="M4 12a8 8 0 0 1 13.700-5.600L20 8.500M20 4v4.500h-4.500M20 12a8 8 0 0 1-13.700 5.600L4 15.500M4 20v-4.500h4.500"/>', 1.9),
  'volume': _s('<path d="M4 9.500v5h3.500L12 18.500v-13L7.500 9.500z"/><path d="M15.500 9a4.200 4.200 0 0 1 0 6M18 6.500a7.800 7.800 0 0 1 0 11"/>', 1.8),
  'volumeOff': _s('<path d="M4 9.500v5h3.500L12 18.500v-13L7.500 9.500z"/><path d="M16 9.500l5 5M21 9.500l-5 5"/>', 1.8),
  'clip': _s('<path d="M8.200 13.800l5.900-5.900a2.300 2.300 0 0 1 3.300 3.300l-7 7a4.300 4.300 0 0 1-6.100-6.100l6.900-6.900a6.200 6.200 0 0 1 8.800 8.800l-3.300 3.300"/>', 1.7),
  'file': _s('<path d="M13.500 3.500H8A3.500 3.500 0 0 0 4.500 7v10A3.500 3.500 0 0 0 8 20.500h8a3.500 3.500 0 0 0 3.500-3.500V9.500z"/><path d="M13.500 3.500V7A2.500 2.500 0 0 0 16 9.500h3.500M8.500 13h5M8.500 16.500h7"/>', 1.8),
  'smile': _s('<circle cx="12" cy="12" r="8.500"/><path d="M8.500 14.200a4.300 4.300 0 0 0 7 0M9 9.500v.6M15 9.500v.6"/>', 1.9),
  'users': _s('<circle cx="9" cy="8.500" r="3.500"/><path d="M2.800 19.500c.9-3.500 3.300-5.200 6.200-5.200s5.300 1.700 6.200 5.200M15.500 5.300a3.500 3.500 0 0 1 0 6.400M17.500 14.800c1.900.7 3.200 2.300 3.800 4.700"/>', 1.8),
  'mute': _s('<path d="M6 16v-5a6 6 0 0 1 9.500-4.900M18 10.500V16l1.500 2H8M10 20.500a2 2 0 0 0 4 0M4 4l16 16"/>', 1.9),
  'thumbtack': '<svg viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg" fill="currentColor"><path d="M14.200 3.300a1 1 0 0 1 1.500 0l5 5a1 1 0 0 1 0 1.500l-.5.400a2.500 2.500 0 0 1-2.400.6l-3.300 3.300c.5 1.600.2 3.300-1 4.500l-.4.400a1 1 0 0 1-1.400 0l-3-3-4.600 4.700a.8.800 0 0 1-1.200-1.200L7.600 15l-3-3a1 1 0 0 1 0-1.400l.4-.4a4.500 4.500 0 0 1 4.500-1l3.300-3.300a2.500 2.500 0 0 1 .6-2.400z"/></svg>',
  'play': '<svg viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg" fill="currentColor"><path d="M7.500 5.300c0-1.200 1.300-1.900 2.300-1.300l10 6.600c.9.600.9 2 0 2.600l-10 6.700c-1 .6-2.300-.1-2.300-1.300z"/></svg>',
  'pause': '<svg viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg" fill="currentColor"><rect x="6" y="4.500" width="4.200" height="15" rx="1.600"/><rect x="13.800" y="4.500" width="4.200" height="15" rx="1.600"/></svg>',
  'fly': '<svg viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg" fill="currentColor"><path d="M4.300 5.700c-.5-1.600 1.100-3 2.600-2.300l13 6.500c1.700.9 1.700 3.300 0 4.200l-13 6.500c-1.500.700-3.100-.7-2.600-2.300L6.200 12z"/></svg>',
  'trash': _s('<path d="M4.500 6.500h15M9 6.500V4.500h6v2M6.500 6.500l.8 12a2 2 0 0 0 2 1.900h5.400a2 2 0 0 0 2-1.900l.8-12M10 10.500v6M14 10.500v6"/>', 1.8),
  'left': _s('<path d="M20 12H4.500M10.500 6l-6 6 6 6"/>', 2.1),
};

/// One icon, coloured like the text around it unless a colour is given.
class Ico extends StatelessWidget {
  const Ico(this.name, {super.key, this.size = 20, this.color});
  final String name;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? DefaultTextStyle.of(context).style.color ?? Z.pine;
    final src = (icons[name] ?? icons['paw']!).replaceAll('currentColor', colorHex(c));
    return SizedBox(width: size, height: size, child: SvgPicture.string(src, width: size, height: size));
  }
}

/// An SVG drawing (pets, product art) scaled into its box.
class SvgArt extends StatelessWidget {
  const SvgArt(this.svg, {super.key, this.width, this.height, this.fit = BoxFit.contain});
  final String svg;
  final double? width, height;
  final BoxFit fit;
  @override
  Widget build(BuildContext context) => SvgPicture.string(svg, width: width, height: height, fit: fit);
}
