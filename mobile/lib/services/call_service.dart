import 'dart:async';
import 'package:flutter_webrtc/flutter_webrtc.dart';

class CallService {
  RTCPeerConnection? pc;
  MediaStream? local;
  MediaStream? remote;
  final _remote = StreamController<MediaStream>.broadcast();
  Stream<MediaStream> get remoteStream => _remote.stream;

  Future<void> start({
    required bool video,
    required Map<String, dynamic>? turn,
    required Future<void> Function(Map<String, dynamic> signal) sendSignal,
  }) async {
    final urls = (turn?['urls'] as List?)?.cast<String>() ?? ['turn:127.0.0.1:3478'];
    final config = {
      'iceServers': [
        {
          'urls': urls,
          'username': turn?['username'],
          'credential': turn?['credential'],
        }
      ],
      'iceTransportPolicy': 'relay',
      'sdpSemantics': 'unified-plan',
    };
    pc = await createPeerConnection(config);
    try {
      local = await navigator.mediaDevices.getUserMedia({
        'audio': true,
        'video': video ? {'facingMode': 'user'} : false,
      });
    } catch (_) {
      local = await navigator.mediaDevices.getUserMedia({
        'audio': true,
        'video': false,
      });
    }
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
  }

  Future<Map<String, dynamic>> createOffer() async {
    final offer = await pc!.createOffer();
    await pc!.setLocalDescription(offer);
    return {'kind': 'offer', 'sdp': offer.sdp, 'type': offer.type};
  }

  Future<Map<String, dynamic>> acceptOffer(Map<String, dynamic> offer) async {
    await pc!.setRemoteDescription(RTCSessionDescription(offer['sdp'] as String, offer['type'] as String));
    final answer = await pc!.createAnswer();
    await pc!.setLocalDescription(answer);
    return {'kind': 'answer', 'sdp': answer.sdp, 'type': answer.type};
  }

  Future<void> acceptAnswer(Map<String, dynamic> answer) async {
    await pc!.setRemoteDescription(RTCSessionDescription(answer['sdp'] as String, answer['type'] as String));
  }

  Future<void> addIce(Map<String, dynamic> ice) async {
    await pc!.addCandidate(RTCIceCandidate(
      ice['candidate'] as String?,
      ice['sdpMid'] as String?,
      ice['sdpMLineIndex'] as int?,
    ));
  }

  Future<void> hangup() async {
    await local?.dispose();
    await remote?.dispose();
    await pc?.close();
    local = null;
    remote = null;
    pc = null;
  }
}
