import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding;
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'chat_media.dart' show voices;
import 'platform/platform.dart';
import 'store.dart';
import 'util.dart';
import 'widgets/common.dart';

/// Audio and video calls between two friends (supabase/chat_plus.sql, part 9).
///
/// The sound and picture go straight from phone to phone (WebRTC). The server only rings the other phone and
/// passes on the two phones' connection details. The one who called makes the offer once the other has picked up.
/// Both listen for changes live and also ask every two seconds until connected, so a lost live message only costs a moment.
enum CallPhase { idle, incoming, calling, connecting, live, ended }

class Calls extends ChangeNotifier {
  CallPhase phase = CallPhase.idle;
  String id = '', thread = '', endText = '';
  String _pickUp = ''; // a call to answer without asking again
  bool finding = false; // it is being looked for: [CallCover] hides the app meanwhile
  bool _silent = false; // it rings on the phone's own screen for calls (CallActivity.kt), not here
  bool _told = false;
  Timer? _findT;
  bool caller = false, video = false;
  bool muted = false, camOff = false, front = true, speaker = false, weak = false;
  bool _theirTrack = false, _theirCam = true;
  bool get theirVideo => _theirTrack && _theirCam;
  DateTime? since;

  RTCPeerConnection? _pc;
  MediaStream? _mine;
  RTCVideoRenderer? mineView, theirView;
  RealtimeChannel? _chan;
  final _ring = SoundBox(loop: true);
  Timer? _poll, _beat, _ringEnd, _dropT, _iceT, _closeT;
  int _seen = 0, _run = 0;
  bool _haveRemote = false, _restarting = false;
  final _early = <RTCIceCandidate>[], _iceOut = <Map<String, dynamic>>[];
  Future<void> _work = Future.value();

  /// the screen of a call (set by the call screen's file, which knows how to draw it)
  void Function()? show;

  bool get busy => phase != CallPhase.idle && phase != CallPhase.ended;
  int get seconds => since == null ? 0 : DateTime.now().difference(since!).inSeconds;

  /* ---------- hearing about calls ---------- */
  void listen() {
    if (_chan != null || !st.cloudOn) return;
    _chan = sb
        .channel('calls')
        .onPostgresChanges(event: PostgresChangeEvent.insert, schema: 'public', table: 'chat_calls', callback: (p) => _rang(p.newRecord))
        .onPostgresChanges(event: PostgresChangeEvent.update, schema: 'public', table: 'chat_calls', callback: (p) => _changed(p.newRecord))
        .onPostgresChanges(event: PostgresChangeEvent.insert, schema: 'public', table: 'call_signals', callback: (p) {
          if (busy && p.newRecord['call'] == id) _pull();
        })
      ..subscribe();
    look();
  }

  void deaf() {
    if (busy) hangUp();
    if (_chan != null) sb.removeChannel(_chan!);
    _chan = null;
  }

  /// is somebody calling right now? (the app was just opened, or a call's notification was tapped)
  Future<void> look() async {
    if (busy || !st.cloudOn || !st.hasPlus) return;
    try {
      final rows = await sb.from('chat_calls').select('id, thread, from_pet, video, state, created_at').eq('state', 'ringing').gt('created_at', DateTime.now().toUtc().subtract(const Duration(seconds: 50)).toIso8601String()).order('created_at', ascending: false).limit(1);
      if (_pickUp.isNotEmpty && !rows.any((r) => r['id'] == _pickUp)) _notFound('Дуудлага дууссан байна.');
      if (rows.isNotEmpty) _rang(rows.first);
    } catch (_) {}
  }

  Future<void> _rang(Map<String, dynamic> r) async {
    if (busy || r['state'] != 'ringing' || st.profiles.any((p) => p.id == r['from_pet'])) return;
    if (r['id'] == id && phase == CallPhase.ended) return;
    if (DateTime.now().millisecondsSinceEpoch - parseTime(r['created_at'].toString()) > 60000) return;
    final cid = r['id'].toString(), t = r['thread'].toString();
    if (st.convo(t) == null) await st.loadFriends().catchError((_) => false);
    if (busy || st.convo(t) == null) return;
    _reset();
    id = cid;
    thread = t;
    video = r['video'] == true;
    caller = false;
    phase = CallPhase.incoming;
    voices.stop();
    final taken = _pickUp == cid;
    if (taken) _pickUp = '';
    final s = WidgetsBinding.instance.lifecycleState;
    _silent = !isWeb && st.push == 'on' && (s == AppLifecycleState.paused || s == AppLifecycleState.hidden);
    if (!taken && !_silent) _ringUp();
    _ringEnd = Timer(const Duration(seconds: 50), () => _finish('Аваагүй дуудлага'));
    _startPoll();
    show?.call();
    notifyListeners();
    if (taken) {
      _findT?.cancel();
      unawaited(answer());
      Timer(const Duration(milliseconds: 450), () { // the call's page has slid in under the cover
        finding = false;
        notifyListeners();
      });
    }
  }

  void _ringUp() {
    _silent = false;
    _ring.playAsset('assets/snd/ring.wav');
    buzz([600, 400, 600, 400, 600, 1200, 600, 400, 600]);
  }

  /// the app is on the screen again. A moment later, because «Авах» may be what brought it there
  void inFront() {
    if (phase != CallPhase.incoming || !_silent) return;
    Timer(const Duration(milliseconds: 400), () {
      if (phase == CallPhase.incoming && _silent) _ringUp();
    });
  }

  /// tells the phone when a call begins and ends ([phoneInCall])
  @override
  void notifyListeners() {
    final on = busy && phase != CallPhase.incoming;
    if (on != _told) phoneInCall(_told = on);
    super.notifyListeners();
  }

  /// «Авах» on a call's notification: it is answered as soon as it is found (the app may still be starting)
  void take(String cid) {
    if (phase == CallPhase.incoming && id == cid) {
      answer();
      return;
    }
    if (busy) return;
    _pickUp = cid;
    finding = true;
    notifyListeners();
    _findT?.cancel();
    _findT = Timer.periodic(const Duration(seconds: 2), (t) => t.tick > 12 ? _notFound('Дуудлагад холбогдож чадсангүй.') : look());
    look();
  }

  void _notFound(String say) {
    _findT?.cancel();
    _pickUp = '';
    finding = false;
    phoneInCall(false);
    notifyListeners();
    if (say.isNotEmpty) toast(say);
  }

  /// gave up while it was being looked for
  void giveUp() {
    if (_pickUp.isEmpty) return;
    if (st.cloudOn) unawaited(_tellEnd(_pickUp, ''));
    _notFound('');
  }

  /* ---------- calling, answering, ending ---------- */
  Future<void> start(Convo c, {required bool withVideo}) async {
    if (busy) return toast('Та өөр дуудлагад байна.');
    if (c.group) return;
    _reset();
    final run = _run, cid = uuid();
    id = cid;
    thread = c.id;
    video = withVideo;
    caller = true;
    phase = CallPhase.calling;
    voices.stop();
    show?.call();
    notifyListeners();
    if (!await _openMedia(run)) return;
    String r = '';
    try {
      r = (await sb.rpc('start_call', params: {'p_id': id, 'p_thread': thread, 'p_pet': c.my, 'p_video': withVideo}).timeout(const Duration(seconds: 15))).toString();
    } catch (_) {}
    if (run != _run) {
      // hung up while it was being placed
      if (r == 'ringing') unawaited(_tellEnd(cid, ''));
      return;
    }
    if (r != 'ringing') {
      return _finish(switch (r) {
        'busy' => 'Одоо өөр дуудлагад байна',
        'closed' => 'Та хоёр найз биш болсон байна',
        'banned' => 'Таны чатлах эрхийг хаасан байна',
        'slow' => 'Олон удаа залгалаа. Түр хүлээнэ үү',
        _ => 'Холбогдож чадсангүй. Интернэтээ шалгана уу',
      });
    }
    _ring.playAsset('assets/snd/dial.wav');
    _ringEnd = Timer(const Duration(seconds: 45), () => hangUp(why: 'missed', text: 'Хариулсангүй'));
    _startPoll();
    _startBeat();
  }

  Future<void> answer() async {
    if (phase != CallPhase.incoming) return;
    final run = _run;
    _ring.pause();
    buzz([0]);
    _ringEnd?.cancel();
    phase = CallPhase.connecting;
    notifyListeners();
    if (!await _openMedia(run)) return;
    dynamic ok;
    try {
      ok = await sb.rpc('answer_call', params: {'p_id': id}).timeout(const Duration(seconds: 15));
    } catch (_) {}
    if (run != _run) return;
    if (ok != true) return _finish('Дуудлага дууссан байна');
    _startBeat();
    await _makePeer(run);
    _pull();
  }

  /// [why]: missed or busy; otherwise the server works out the rest from who hangs up and when
  void hangUp({String why = '', String text = 'Дуудлага дууслаа'}) {
    if (!busy) return;
    unawaited(_tellEnd(id, why));
    _finish(text);
  }

  Future<void> _tellEnd(String cid, String why) async {
    for (var i = 0; i < 3; i++) {
      try {
        await sb.rpc('end_call', params: {'p_id': cid, 'p_why': why}).timeout(const Duration(seconds: 8));
        return;
      } catch (_) {
        await Future.delayed(const Duration(seconds: 1));
      }
    }
  }

  /// closes everything on this phone; the screen says [text] for a moment
  void _finish(String text) {
    if (!busy) return;
    _run++;
    phase = CallPhase.ended;
    endText = text;
    _release();
    notifyListeners();
    _closeT = Timer(const Duration(milliseconds: 1500), () {
      if (phase != CallPhase.ended) return;
      phase = CallPhase.idle;
      notifyListeners();
    });
  }

  void _release() {
    for (final t in [_poll, _beat, _ringEnd, _dropT, _iceT]) {
      t?.cancel();
    }
    _ring.pause();
    buzz([0]);
    final pc = _pc, mine = _mine, a = mineView, b = theirView;
    _pc = null;
    _mine = null;
    mineView = theirView = null;
    // the picture stays in the tree until this frame is over
    Future.delayed(const Duration(milliseconds: 60), () async {
      try {
        for (final t in mine?.getTracks() ?? <MediaStreamTrack>[]) {
          await t.stop();
        }
        a?.srcObject = null;
        b?.srcObject = null;
        await pc?.close();
        await mine?.dispose();
        await a?.dispose();
        await b?.dispose();
      } catch (_) {}
    });
  }

  void _reset() {
    _closeT?.cancel();
    _run++;
    _seen = 0;
    _haveRemote = _restarting = false;
    _early.clear();
    _iceOut.clear();
    _work = Future.value();
    muted = camOff = _theirTrack = weak = false;
    _theirCam = true;
    front = true;
    since = null;
    endText = '';
  }

  /* ---------- my microphone and camera ---------- */
  Map<String, dynamic> get _cam => {'facingMode': front ? 'user' : 'environment', 'width': {'ideal': 1280}, 'height': {'ideal': 720}, 'frameRate': {'ideal': 30}};

  Future<bool> _openMedia(int run) async {
    const audio = {'echoCancellation': true, 'noiseSuppression': true, 'autoGainControl': true};
    MediaStream? s;
    try {
      s = await navigator.mediaDevices.getUserMedia({'audio': audio, 'video': video ? _cam : false});
    } catch (_) {
      if (video) {
        // no camera, or it was not allowed: they can still see the other side and talk
        try {
          s = await navigator.mediaDevices.getUserMedia({'audio': audio, 'video': false});
          camOff = true;
        } catch (_) {}
      }
    }
    if (run != _run) {
      for (final t in s?.getTracks() ?? <MediaStreamTrack>[]) {
        unawaited(t.stop());
      }
      return false;
    }
    if (s == null) {
      if (!caller) unawaited(_tellEnd(id, ''));
      _finish('Микрофоны зөвшөөрөл хэрэгтэй');
      toast('Дуудлага хийхийн тулд микрофон${video ? ', камерын' : 'ы'} зөвшөөрлөө тохиргооноос нээнэ үү.');
      return false;
    }
    _mine = s;
    final a = RTCVideoRenderer(), b = RTCVideoRenderer();
    await Future.wait([a.initialize(), b.initialize()]);
    if (run != _run) {
      unawaited(a.dispose());
      unawaited(b.dispose());
      return false;
    }
    a.srcObject = s;
    mineView = a;
    theirView = b;
    if (!kIsWeb) {
      speaker = video;
      Helper.setSpeakerphoneOn(speaker).catchError((_) {});
    }
    notifyListeners();
    return true;
  }

  void toggleMute() {
    muted = !muted;
    for (final t in _mine?.getAudioTracks() ?? <MediaStreamTrack>[]) {
      t.enabled = !muted;
    }
    notifyListeners();
  }

  void toggleCam() {
    final v = _mine?.getVideoTracks() ?? <MediaStreamTrack>[];
    if (v.isEmpty) return toast('Камер ажиллахгүй байна.');
    camOff = !camOff;
    for (final t in v) {
      t.enabled = !camOff;
    }
    _signal({'cam': !camOff});
    notifyListeners();
  }

  void toggleSpeaker() {
    speaker = !speaker;
    Helper.setSpeakerphoneOn(speaker).catchError((_) {});
    notifyListeners();
  }

  Future<void> flipCam() async {
    final old = _mine?.getVideoTracks().firstOrNull;
    if (old == null) return;
    try {
      if (!kIsWeb) {
        await Helper.switchCamera(old);
        front = !front;
      } else {
        final run = _run;
        front = !front;
        await old.stop(); // phones allow only one camera at a time
        MediaStream s;
        try {
          s = await navigator.mediaDevices.getUserMedia({'audio': false, 'video': _cam});
        } catch (_) {
          front = !front;
          s = await navigator.mediaDevices.getUserMedia({'audio': false, 'video': _cam});
        }
        final t = s.getVideoTracks().first;
        if (run != _run) {
          unawaited(t.stop());
          return;
        }
        t.enabled = !camOff;
        for (final x in await _pc?.getSenders() ?? <RTCRtpSender>[]) {
          if (x.track?.kind == 'video') await x.replaceTrack(t);
        }
        await _mine?.removeTrack(old);
        await _mine?.addTrack(t);
        mineView?.srcObject = _mine;
      }
    } catch (_) {
      toast('Камер солих боломжгүй байна.');
    }
    notifyListeners();
  }

  /* ---------- the connection ---------- */
  Future<List<Map<String, dynamic>>> _servers() async {
    try {
      // supabase/functions/turn: a relay for phones that cannot reach each other directly
      final r = await sb.functions.invoke('turn').timeout(const Duration(seconds: 4));
      final l = (r.data as Map)['iceServers'] as List;
      if (l.isNotEmpty) return [for (final x in l) Map<String, dynamic>.from(x as Map)];
    } catch (_) {}
    return [
      {'urls': ['stun:stun.cloudflare.com:3478', 'stun:stun.l.google.com:19302']},
    ];
  }

  Future<void> _makePeer(int run) async {
    if (_pc != null) return;
    final servers = await _servers();
    if (run != _run || _pc != null) return;
    final pc = await createPeerConnection({'iceServers': servers, 'sdpSemantics': 'unified-plan'});
    if (run != _run) {
      unawaited(pc.close());
      return;
    }
    _pc = pc;
    pc.onIceCandidate = (c) {
      if ((c.candidate ?? '').isEmpty) return;
      _iceOut.add({'candidate': c.candidate, 'sdpMid': c.sdpMid, 'sdpMLineIndex': c.sdpMLineIndex});
      _iceT ??= Timer(const Duration(milliseconds: 250), () {
        _iceT = null;
        _signal({'ice': _iceOut.toList()});
        _iceOut.clear();
      });
    };
    pc.onTrack = (e) async {
      if (run != _run) return;
      var s = e.streams.firstOrNull;
      s ??= (theirView?.srcObject ?? await createLocalMediaStream('their'))..addTrack(e.track);
      theirView?.srcObject = s;
      if (e.track.kind == 'video') _theirTrack = true;
      notifyListeners();
    };
    pc.onConnectionState = (s) {
      if (run != _run) return;
      switch (s) {
        case RTCPeerConnectionState.RTCPeerConnectionStateConnected:
          _ring.pause();
          _dropT?.cancel();
          _dropT = null;
          _restarting = weak = false;
          since ??= DateTime.now();
          phase = CallPhase.live;
          _poll?.cancel();
          _poll = Timer.periodic(const Duration(seconds: 6), (_) => _pull());
          notifyListeners();
        case RTCPeerConnectionState.RTCPeerConnectionStateDisconnected || RTCPeerConnectionState.RTCPeerConnectionStateFailed:
          weak = true;
          notifyListeners();
          _dropT ??= Timer(const Duration(seconds: 25), () => hangUp(text: since == null ? 'Холбогдож чадсангүй' : 'Холболт тасарлаа'));
          if (caller && !_restarting) {
            _restarting = true;
            Timer(const Duration(seconds: 2), () {
              if (run == _run && weak) _offer(run, restart: true);
            });
          }
        default:
      }
    };
    for (final t in _mine!.getTracks()) {
      await pc.addTrack(t, _mine!);
    }
    if (video && _mine!.getVideoTracks().isEmpty) {
      await pc.addTransceiver(kind: RTCRtpMediaType.RTCRtpMediaTypeVideo, init: RTCRtpTransceiverInit(direction: TransceiverDirection.RecvOnly));
    }
    if (camOff) unawaited(_signal({'cam': false}));
    // connected within half a minute or not at all
    Timer(const Duration(seconds: 30), () {
      if (run == _run && since == null) hangUp(text: 'Холбогдож чадсангүй');
    });
  }

  Future<void> _offer(int run, {bool restart = false}) async {
    final pc = _pc;
    if (pc == null || run != _run) return;
    try {
      final o = await pc.createOffer(restart ? {'iceRestart': true} : {});
      await pc.setLocalDescription(o);
      await _signal({'sdp': o.sdp, 'type': o.type});
    } catch (e) {
      debugPrint('offer $e');
    }
  }

  Future<void> _signal(Map<String, dynamic> d) async {
    final cid = id;
    for (var i = 0; i < 3 && busy && cid == id; i++) {
      try {
        await sb.rpc('call_signal', params: {'p_id': cid, 'p_data': {...d, 'c': caller}}).timeout(const Duration(seconds: 8));
        return;
      } catch (_) {
        await Future.delayed(const Duration(milliseconds: 600));
      }
    }
  }

  /* ---------- keeping in step with the other phone ---------- */
  void _startPoll() {
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 2), (_) => _pull());
  }

  void _startBeat() {
    _beat?.cancel();
    _beat = Timer.periodic(const Duration(seconds: 15), (_) async {
      final run = _run;
      try {
        final ok = await sb.rpc('call_beat', params: {'p_id': id});
        if (ok == false && run == _run) _finish('Дуудлага дууслаа');
      } catch (_) {}
    });
  }

  void _changed(Map<String, dynamic> r) {
    if (!busy || r['id'] != id) return;
    if (r['state'] == 'ended') {
      return _finish(switch (r['outcome']) {
        'declined' => 'Дуудлагыг аваагүй',
        'cancelled' || 'missed' => caller ? 'Хариулсангүй' : 'Аваагүй дуудлага',
        'busy' => 'Одоо завгүй байна',
        _ => 'Дуудлага дууслаа',
      });
    }
    if (r['state'] == 'live') {
      if (caller && phase == CallPhase.calling) {
        _ringEnd?.cancel();
        _ring.pause();
        phase = CallPhase.connecting;
        notifyListeners();
        final run = _run;
        _makePeer(run).then((_) => _offer(run)).catchError((e) {
          debugPrint('peer $e');
          if (run == _run) hangUp(text: 'Холбогдож чадсангүй');
        });
      } else if (!caller && phase == CallPhase.incoming) {
        _finish('Өөр утсан дээр авлаа');
      }
    }
  }

  /// what is new about this call: its state, and the other phone's connection details, in the order they were sent
  void _pull() {
    final run = _run;
    _work = _work.then((_) async {
      if (run != _run) return;
      try {
        final r = await sb.from('chat_calls').select('id, state, outcome').eq('id', id).maybeSingle().timeout(const Duration(seconds: 8));
        if (run != _run) return;
        if (r == null) return _finish('Дуудлага дууслаа'); // no longer friends
        _changed(r);
        if (run != _run || phase == CallPhase.incoming || _pc == null) return;
        final rows = await sb.from('call_signals').select('id, data').eq('call', id).gt('id', _seen).order('id').timeout(const Duration(seconds: 8));
        for (final x in rows) {
          if (run != _run) return;
          _seen = (x['id'] as num).toInt();
          final d = x['data'] as Map;
          if (d['c'] != caller) await _take(d, run);
        }
      } catch (e) {
        debugPrint('call $e');
      }
    });
  }

  Future<void> _take(Map d, int run) async {
    final pc = _pc;
    if (pc == null) return;
    if (d['cam'] is bool) {
      _theirCam = d['cam'] == true;
      notifyListeners();
    }
    if (d['sdp'] != null) {
      await pc.setRemoteDescription(RTCSessionDescription(d['sdp'].toString(), d['type'].toString()));
      _haveRemote = true;
      for (final c in _early) {
        await pc.addCandidate(c);
      }
      _early.clear();
      if (d['type'] == 'offer' && run == _run) {
        final a = await pc.createAnswer({});
        await pc.setLocalDescription(a);
        await _signal({'sdp': a.sdp, 'type': a.type});
      }
    }
    for (final c in (d['ice'] as List? ?? []).whereType<Map>()) {
      final ice = RTCIceCandidate(c['candidate']?.toString(), c['sdpMid']?.toString(), (c['sdpMLineIndex'] as num?)?.toInt());
      if (_haveRemote) {
        await pc.addCandidate(ice).catchError((_) {});
      } else {
        _early.add(ice);
      }
    }
  }
}

final calls = Calls();
