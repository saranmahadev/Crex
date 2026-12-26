import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'media.dart';
import 'policy.dart';

class WebRtcEngine implements MediaEngine {
  WebRtcEngine({this.servers = iceServers});

  final List<Map<String, String>> servers;

  static const _audio = {
    'echoCancellation': true,
    'noiseSuppression': true,
    'autoGainControl': true,
    'channelCount': 1,
  };

  @override
  Future<LocalMedia?> open() async {
    try {
      final stream = await navigator.mediaDevices.getUserMedia({
        'audio': _audio,
        'video': false,
      });
      return _Local(stream);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<PeerLink> connect(
    LocalMedia? local, {
    required void Function(Map<String, Object?> candidate) onCandidate,
    required void Function(LinkState state) onState,
    required VoidCallback onVideo,
  }) async {
    final pc = await createPeerConnection({
      'iceServers': servers,
      'sdpSemantics': 'unified-plan',
      'bundlePolicy': 'max-bundle',
    });
    final link = _Link(pc, local as _Local?, onVideo);
    pc.onIceCandidate = (c) {
      if (c.candidate == null) return;
      onCandidate({
        'candidate': c.candidate,
        'sdpMid': c.sdpMid,
        'sdpMLineIndex': c.sdpMLineIndex,
      });
    };
    pc.onConnectionState = (s) => onState(switch (s) {
      RTCPeerConnectionState.RTCPeerConnectionStateConnected =>
        LinkState.connected,
      RTCPeerConnectionState.RTCPeerConnectionStateDisconnected =>
        LinkState.disconnected,
      RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
      RTCPeerConnectionState.RTCPeerConnectionStateClosed => LinkState.failed,
      _ => LinkState.connecting,
    });
    pc.onTrack = link.onTrack;
    local?.links.add(link);
    return link;
  }

  @override
  Future<void> speaker(bool on) async {
    if (kIsWeb) return;
    try {
      await Helper.setSpeakerphoneOn(on);
    } catch (_) {
      // The phone keeps its own choice.
    }
  }
}

class _Local implements LocalMedia {
  _Local(this.audio);

  final MediaStream audio;
  MediaStream? camera;
  final links = <_Link>{};
  RTCVideoRenderer? _renderer;

  MediaStreamTrack? get videoTrack => camera?.getVideoTracks().firstOrNull;
  MediaStreamTrack get audioTrack => audio.getAudioTracks().first;

  @override
  bool get hasMic => audio.getAudioTracks().isNotEmpty;

  @override
  bool get hasCamera => camera != null;

  @override
  set micOn(bool on) => audioTrack.enabled = on;

  @override
  Future<void> setCamera(bool on) async {
    if (on == hasCamera) return;
    if (on) {
      try {
        camera = await navigator.mediaDevices.getUserMedia({
          'audio': false,
          'video': {
            'facingMode': 'user',
            'width': {'ideal': captureWidth},
            'height': {'ideal': captureHeight},
            'frameRate': {'ideal': captureFps},
          },
        });
      } catch (_) {
        return;
      }
      final renderer = RTCVideoRenderer();
      await renderer.initialize();
      renderer.srcObject = camera;
      _renderer = renderer;
    }
    final closing = on ? null : camera;
    if (!on) camera = null;
    for (final link in links) {
      await link.sendVideo(videoTrack);
    }
    if (closing != null) {
      for (final track in closing.getTracks()) {
        await track.stop();
      }
      await closing.dispose();
      final renderer = _renderer;
      _renderer = null;
      renderer?.srcObject = null;
      await renderer?.dispose();
    }
  }

  @override
  Future<void> flipCamera() async {
    final track = videoTrack;
    if (track != null) await Helper.switchCamera(track);
  }

  @override
  Widget? preview({bool mirror = true}) => _renderer == null
      ? null
      : RTCVideoView(
          _renderer!,
          mirror: mirror,
          objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
        );

  @override
  Future<void> dispose() async {
    await setCamera(false);
    for (final track in audio.getTracks()) {
      await track.stop();
    }
    await audio.dispose();
  }
}

class _Link implements PeerLink {
  _Link(this.pc, this.local, this.onVideo);

  final RTCPeerConnection pc;
  final _Local? local;
  final VoidCallback onVideo;
  RTCRtpSender? _audio, _video;
  RTCVideoRenderer? _renderer;
  MediaStreamTrack? _remoteAudio;
  MediaStream? _remote;
  VideoParams _wanted = VideoParams.off;
  bool _play = true, _closed = false;

  Future<void> onTrack(RTCTrackEvent event) async {
    if (event.track.kind == 'audio') {
      _remoteAudio = event.track..enabled = _play;
      return;
    }
    final stream = event.streams.firstOrNull ?? await _wrap(event.track);
    final renderer = _renderer ?? RTCVideoRenderer();
    if (_renderer == null) await renderer.initialize();
    if (_closed) return renderer.dispose();
    renderer.srcObject = stream;
    _renderer = renderer;
    onVideo();
  }

  Future<MediaStream> _wrap(MediaStreamTrack track) async {
    final stream = _remote ??= await createLocalMediaStream('remote');
    await stream.addTrack(track);
    return stream;
  }

  @override
  Future<String> offer({bool restart = false}) async {
    if (_audio == null) {
      // Both directions from the start, so a camera can come on later without
      // negotiating again.
      final both = RTCRtpTransceiverInit(
        direction: TransceiverDirection.SendRecv,
      );
      _audio = (await pc.addTransceiver(
        kind: RTCRtpMediaType.RTCRtpMediaTypeAudio,
        init: both,
      )).sender;
      _video = (await pc.addTransceiver(
        kind: RTCRtpMediaType.RTCRtpMediaTypeVideo,
        init: both,
      )).sender;
      await _audio!.replaceTrack(local?.audioTrack);
      await _video!.replaceTrack(local?.videoTrack);
    }
    final offer = await pc.createOffer({'iceRestart': restart});
    final sdp = tuneOpus(offer.sdp!);
    await pc.setLocalDescription(RTCSessionDescription(sdp, 'offer'));
    await _apply();
    return sdp;
  }

  @override
  Future<String> answer(String offer) async {
    await pc.setRemoteDescription(RTCSessionDescription(offer, 'offer'));
    for (final t in await pc.getTransceivers()) {
      final kind = t.receiver.track?.kind;
      await t.setDirection(TransceiverDirection.SendRecv);
      if (kind == 'audio') {
        _audio = t.sender;
        if (local != null) await t.sender.replaceTrack(local!.audioTrack);
      } else if (kind == 'video') {
        _video = t.sender;
        await t.sender.replaceTrack(local?.videoTrack);
      }
    }
    final answer = await pc.createAnswer();
    final sdp = tuneOpus(answer.sdp!);
    await pc.setLocalDescription(RTCSessionDescription(sdp, 'answer'));
    await _apply();
    return sdp;
  }

  @override
  Future<void> acceptAnswer(String answer) async {
    await pc.setRemoteDescription(RTCSessionDescription(answer, 'answer'));
    await _apply();
  }

  @override
  Future<void> addCandidate(Map<String, Object?> candidate) => pc.addCandidate(
    RTCIceCandidate(
      candidate['candidate'] as String?,
      candidate['sdpMid'] as String?,
      (candidate['sdpMLineIndex'] as num?)?.toInt(),
    ),
  );

  Future<void> sendVideo(MediaStreamTrack? track) async {
    if (_closed) return;
    await _video?.replaceTrack(track);
    await _apply();
  }

  @override
  Future<void> setVideo(VideoParams video) async {
    _wanted = video;
    await _apply();
  }

  /// Bitrate, frame rate and size for this person alone.
  Future<void> _apply() async {
    await _limit(_audio, (e) => e.maxBitrate = audioBitrate);
    await _limit(_video, (e) {
      e.active = _wanted.active;
      if (!_wanted.active) return;
      e.maxBitrate = _wanted.bitrate;
      e.maxFramerate = _wanted.fps;
      e.scaleResolutionDownBy = _wanted.scale;
    });
  }

  Future<void> _limit(
    RTCRtpSender? sender,
    void Function(RTCRtpEncoding) change,
  ) async {
    if (sender == null || _closed) return;
    try {
      final parameters = sender.parameters;
      final encodings = parameters.encodings;
      if (encodings == null || encodings.isEmpty) return;
      encodings.forEach(change);
      await sender.setParameters(parameters);
    } catch (e) {
      // Not every phone allows every limit.
      debugPrint('sender limit refused: $e');
    }
  }

  @override
  set playAudio(bool play) {
    _play = play;
    _remoteAudio?.enabled = play;
  }

  @override
  Widget? video() => _renderer == null
      ? null
      : RTCVideoView(
          _renderer!,
          objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
        );

  @override
  Future<LinkStats> stats() async {
    if (_closed) return const LinkStats();
    final reports = await pc.getStats();
    final byId = {for (final r in reports) r.id: r};
    num n(Map<dynamic, dynamic> v, String key) =>
        num.tryParse('${v[key] ?? ''}') ?? 0;
    var sent = 0, received = 0, lost = 0, got = 0;
    var rtt = 0.0, level = 0.0;
    double? available, mine;
    String? candidate;
    Map<dynamic, dynamic>? pair;
    for (final r in reports) {
      final v = r.values;
      switch (r.type) {
        case 'transport':
          final id = v['selectedCandidatePairId'];
          if (id != null) pair = byId[id]?.values;
        case 'candidate-pair':
          if (v['nominated'] == true && v['state'] == 'succeeded') pair ??= v;
        case 'inbound-rtp':
          lost += n(v, 'packetsLost').toInt();
          got += n(v, 'packetsReceived').toInt();
          if (v['kind'] == 'audio') level = n(v, 'audioLevel').toDouble();
        case 'media-source':
          if (v['kind'] == 'audio') mine = n(v, 'audioLevel').toDouble();
      }
    }
    if (pair != null) {
      sent = n(pair, 'bytesSent').toInt();
      received = n(pair, 'bytesReceived').toInt();
      rtt = n(pair, 'currentRoundTripTime') * 1000;
      final bw = n(pair, 'availableOutgoingBitrate');
      if (bw > 0) available = bw.toDouble();
      candidate =
          byId[pair['localCandidateId']]?.values['candidateType'] as String?;
    }
    // Loss since the last reading, not over the whole call.
    final dLost = lost - _lost, dGot = got - _got;
    _lost = lost;
    _got = got;
    return LinkStats(
      bytesSent: sent,
      bytesReceived: received,
      loss: dLost + dGot > 0 ? (dLost / (dLost + dGot)).clamp(0, 1) : 0,
      rttMs: rtt,
      availableBitrate: available,
      localLevel: mine,
      remoteLevel: level,
      candidateType: candidate,
    );
  }

  int _lost = 0, _got = 0;

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    local?.links.remove(this);
    final renderer = _renderer;
    _renderer = null;
    renderer?.srcObject = null;
    await renderer?.dispose();
    await _remote?.dispose();
    await pc.close();
    await pc.dispose();
  }
}
