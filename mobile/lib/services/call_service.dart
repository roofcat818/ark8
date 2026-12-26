import 'dart:async';
import 'package:flutter_webrtc/flutter_webrtc.dart';

const kDefaultStunUrls = [
  'stun:stun.l.google.com:19302',
  'stun:stun1.l.google.com:19302',
  'stun:stun.cloudflare.com:3478',
];

class CallService {
  RTCPeerConnection? pc;
  MediaStream? local;
  MediaStream? remote;
  bool remoteDescriptionSet = false;
  bool muted = false;
  bool speakerOn = true;
  final _pendingIce = <Map<String, dynamic>>[];
  final _remote = StreamController<MediaStream>.broadcast();
  Stream<MediaStream> get remoteStream => _remote.stream;

  Future<void> start({
    required bool video,
    required Map<String, dynamic>? turn,
    required String iceTransportPolicy,
    required Future<void> Function(Map<String, dynamic> signal) sendSignal,
  }) async {
    await hangup();
    final urls = (turn?['urls'] as List?)?.map((e) => e.toString()).where((u) => u.isNotEmpty).toList();
    final iceUrls = (urls == null || urls.isEmpty) ? kDefaultStunUrls : urls;
    final config = {
      'iceServers': [
        {
          'urls': iceUrls,
          if (turn?['username'] != null) 'username': turn?['username'],
          if (turn?['credential'] != null) 'credential': turn?['credential'],
        }
      ],
      'iceTransportPolicy': iceTransportPolicy == 'relay' ? 'relay' : 'all',
      'sdpSemantics': 'unified-plan',
    };
    pc = await createPeerConnection(config);
    local = await navigator.mediaDevices.getUserMedia({
      'audio': true,
      'video': video ? {'facingMode': 'user'} : false,
    });
    for (final track in local!.getTracks()) {
      await pc!.addTrack(track, local!);
    }
    pc!.onTrack = (event) {
      if (event.streams.isNotEmpty) {
        remote = event.streams.first;
        _remote.add(remote!);
      }
    };
    pc!.onIceCandidate = (candidate) {
      if (candidate.candidate == null) return;
      sendSignal({
        'kind': 'ice',
        'candidate': candidate.candidate,
        'sdpMid': candidate.sdpMid,
        'sdpMLineIndex': candidate.sdpMLineIndex,
      });
    };
    await Helper.setSpeakerphoneOn(speakerOn);
  }

  Future<Map<String, dynamic>> createOffer() async {
    final offer = await pc!.createOffer();
    await pc!.setLocalDescription(offer);
    return {'kind': 'offer', 'sdp': offer.sdp, 'type': offer.type};
  }

  Future<Map<String, dynamic>> acceptOffer(Map<String, dynamic> offer) async {
    await pc!.setRemoteDescription(RTCSessionDescription(offer['sdp'] as String, offer['type'] as String));
    remoteDescriptionSet = true;
    await _flushIce();
    final answer = await pc!.createAnswer();
    await pc!.setLocalDescription(answer);
    return {'kind': 'answer', 'sdp': answer.sdp, 'type': answer.type};
  }

  Future<void> acceptAnswer(Map<String, dynamic> answer) async {
    await pc!.setRemoteDescription(RTCSessionDescription(answer['sdp'] as String, answer['type'] as String));
    remoteDescriptionSet = true;
    await _flushIce();
  }

  Future<void> addIce(Map<String, dynamic> ice) async {
    if (pc == null || !remoteDescriptionSet) {
      _pendingIce.add(ice);
      return;
    }
    await _applyIce(ice);
  }

  Future<void> _flushIce() async {
    final queued = List<Map<String, dynamic>>.from(_pendingIce);
    _pendingIce.clear();
    for (final ice in queued) {
      await _applyIce(ice);
    }
  }

  Future<void> _applyIce(Map<String, dynamic> ice) async {
    final index = ice['sdpMLineIndex'];
    await pc!.addCandidate(RTCIceCandidate(
      ice['candidate'] as String?,
      ice['sdpMid'] as String?,
      index is int ? index : int.tryParse('$index'),
    ));
  }

  Future<void> setMuted(bool value) async {
    muted = value;
    for (final track in local?.getAudioTracks() ?? const <MediaStreamTrack>[]) {
      track.enabled = !value;
    }
  }

  Future<void> setSpeaker(bool value) async {
    speakerOn = value;
    await Helper.setSpeakerphoneOn(value);
  }

  Future<void> flipCamera() async {
    final tracks = local?.getVideoTracks() ?? const <MediaStreamTrack>[];
    if (tracks.isEmpty) return;
    await Helper.switchCamera(tracks.first);
  }

  Future<void> hangup() async {
    _pendingIce.clear();
    remoteDescriptionSet = false;
    muted = false;
    try {
      await local?.dispose();
    } catch (_) {}
    try {
      await remote?.dispose();
    } catch (_) {}
    try {
      await pc?.close();
    } catch (_) {}
    local = null;
    remote = null;
    pc = null;
  }
}
