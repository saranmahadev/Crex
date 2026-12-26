/// The phone's camera, microphone and connections, behind an interface so the
/// call's logic can be tested without them.
library;

import 'package:flutter/widgets.dart';

import 'policy.dart';

/// Audio and video captured on this phone.
abstract interface class LocalMedia {
  bool get hasMic;
  bool get hasCamera;
  set micOn(bool on);
  Future<void> setCamera(bool on);
  Future<void> flipCamera();
  Widget? preview({bool mirror});
  Future<void> dispose();
}

enum LinkState { connecting, connected, disconnected, failed }

/// Counters of one connection.
class LinkStats {
  const LinkStats({
    this.bytesSent = 0,
    this.bytesReceived = 0,
    this.loss = 0,
    this.rttMs = 0,
    this.availableBitrate,
    this.localLevel,
    this.remoteLevel = 0,
    this.candidateType,
  });
  final int bytesSent, bytesReceived;
  final double loss, rttMs;
  final double? availableBitrate, localLevel;
  final double remoteLevel;

  /// 'host', 'srflx' or 'prflx': never 'relay', as none is configured.
  final String? candidateType;
}

/// One direct connection to one person.
abstract interface class PeerLink {
  Future<String> offer({bool restart = false});

  /// Takes their offer and returns the answer.
  Future<String> answer(String offer);
  Future<void> acceptAnswer(String answer);

  /// Only after their offer or answer has been applied.
  Future<void> addCandidate(Map<String, Object?> candidate);
  Future<void> setVideo(VideoParams video);

  /// Stops or resumes playing them on this phone.
  set playAudio(bool play);
  Widget? video();
  Future<LinkStats> stats();
  Future<void> close();
}

abstract interface class MediaEngine {
  /// Set at startup; tests use a fake.
  static MediaEngine? instance;

  /// Null when the microphone is refused.
  Future<LocalMedia?> open();

  Future<PeerLink> connect(
    LocalMedia? local, {
    required void Function(Map<String, Object?> candidate) onCandidate,
    required void Function(LinkState state) onState,
    required VoidCallback onVideo,
  });

  Future<void> speaker(bool on);
}
