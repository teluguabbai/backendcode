import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../models/room.dart';
import '../../providers/auth_provider.dart';
import '../../providers/room_provider.dart';
import '../../services/api_service.dart';
import '../../services/signaling_service.dart';

/// Full WebRTC call screen.
///
/// Connects to the Django Channels signaling server, creates an
/// RTCPeerConnection and handles the offer/answer/ICE flow.
class RoomScreen extends StatefulWidget {
  const RoomScreen({super.key, required this.room});
  final Room room;

  @override
  State<RoomScreen> createState() => _RoomScreenState();
}

class _RoomScreenState extends State<RoomScreen> {
  late SignalingService _signaling;

  // WebRTC
  RTCPeerConnection? _pc;
  MediaStream? _localStream;
  final _localRenderer  = RTCVideoRenderer();
  final _remoteRenderer = RTCVideoRenderer();

  // State
  String _status = 'Connecting...';
  String? _remoteUserId;
  bool _micOn  = true;
  bool _camOn  = true;
  bool _connected = false;
  StreamSubscription? _sigSub;

  @override
  void initState() {
    super.initState();
    _initRenderers();
  }

  Future<void> _initRenderers() async {
    await _localRenderer.initialize();
    await _remoteRenderer.initialize();
    await _initSignaling();
  }

  Future<void> _initSignaling() async {
    final token = ApiService.instance.accessToken ?? '';
    _signaling = SignalingService(roomId: widget.room.roomId, token: token);
    _signaling.connect();

    _sigSub = _signaling.messages.listen(_onSignalingMessage);
    _signaling.joinRoom();

    // Fetch ICE config from backend
    await context.read<RoomProvider>().loadIceConfig();
    setState(() => _status = 'Waiting for peers…');
  }

  Future<void> _onSignalingMessage(Map<String, dynamic> msg) async {
    final type = msg['type'] as String?;

    switch (type) {
      case 'user_joined':
        final uid = msg['user_id'] as String;
        final me = context.read<AuthProvider>().user?.id;
        if (uid != me) {
          setState(() {
            _remoteUserId = uid;
            _status = '${msg['username']} joined — starting call…';
          });
          await _startCall(uid);
        }

      case 'offer':
        if (msg['target'] == null ||
            msg['target'] == context.read<AuthProvider>().user?.id) {
          await _handleOffer(msg);
        }

      case 'answer':
        if (msg['target'] == context.read<AuthProvider>().user?.id) {
          await _handleAnswer(msg);
        }

      case 'ice_candidate':
        if (msg['target'] == null ||
            msg['target'] == context.read<AuthProvider>().user?.id) {
          await _handleIceCandidate(msg);
        }

      case 'call_end':
        _handleCallEnd();

      case 'user_left':
        setState(() => _status = '${msg['username']} left the call.');
        _pc?.close();

      case 'ws_closed':
      case 'ws_error':
        setState(() => _status = 'Connection lost.');
    }
  }

  // ── WebRTC ──────────────────────────────────────────────────────────────────

  Future<void> _startCall(String targetUserId) async {
    await _createPeerConnection();
    await _addLocalStream();

    final offer = await _pc!.createOffer();
    await _pc!.setLocalDescription(offer);

    _signaling.sendOffer(offer.toMap(), targetUserId);
    setState(() => _status = 'Offer sent — waiting for answer…');
  }

  Future<void> _handleOffer(Map<String, dynamic> msg) async {
    _remoteUserId = msg['sender_id'] as String?;
    await _createPeerConnection();
    await _addLocalStream();

    final sdp = msg['sdp'] as Map<String, dynamic>;
    await _pc!.setRemoteDescription(
        RTCSessionDescription(sdp['sdp'] as String, sdp['type'] as String));

    final answer = await _pc!.createAnswer();
    await _pc!.setLocalDescription(answer);

    if (_remoteUserId != null) {
      _signaling.sendAnswer(answer.toMap(), _remoteUserId!);
    }
    setState(() => _status = 'Answer sent…');
  }

  Future<void> _handleAnswer(Map<String, dynamic> msg) async {
    final sdp = msg['sdp'] as Map<String, dynamic>;
    await _pc?.setRemoteDescription(
        RTCSessionDescription(sdp['sdp'] as String, sdp['type'] as String));
    setState(() => _status = 'Connected!');
  }

  Future<void> _handleIceCandidate(Map<String, dynamic> msg) async {
    final c = msg['candidate'] as Map<String, dynamic>;
    await _pc?.addCandidate(RTCIceCandidate(
      c['candidate'] as String?,
      c['sdpMid'] as String?,
      c['sdpMLineIndex'] as int?,
    ));
  }

  void _handleCallEnd() {
    setState(() {
      _status = 'Call ended.';
      _connected = false;
    });
    _pc?.close();
  }

  Future<void> _createPeerConnection() async {
    if (_pc != null) return;

    final iceConfig =
        context.read<RoomProvider>().iceConfig ??
            {
              'iceServers': [
                {'urls': 'stun:stun.l.google.com:19302'},
                {'urls': 'stun:stun1.l.google.com:19302'},
              ]
            };

    _pc = await createPeerConnection({
      ...iceConfig,
      'sdpSemantics': 'unified-plan',
      'bundlePolicy': 'max-bundle',
      'rtcpMuxPolicy': 'require',
    });

    _pc!.onIceCandidate = (candidate) {
      _signaling.sendIceCandidate(candidate.toMap(), _remoteUserId);
    };

    _pc!.onConnectionState = (state) {
      setState(() {
        _connected =
            state == RTCPeerConnectionState.RTCPeerConnectionStateConnected;
        _status = state.name;
      });
    };

    _pc!.onTrack = (event) {
      if (event.streams.isNotEmpty) {
        setState(() {
          _remoteRenderer.srcObject = event.streams.first;
        });
      }
    };
  }

  Future<void> _addLocalStream() async {
    if (_localStream != null) return;
    try {
      _localStream = await navigator.mediaDevices.getUserMedia({
        'audio': {
          'echoCancellation': true,
          'noiseSuppression': true,
          'autoGainControl': true,
        },
        'video': widget.room.roomType == 'video'
            ? {
                'facingMode': 'user',
                'width': {'ideal': 640, 'max': 1280},
                'height': {'ideal': 480, 'max': 720},
                'frameRate': {'ideal': 24, 'max': 30},
              }
            : false,
      });
      _localRenderer.srcObject = _localStream;
      _localStream!.getTracks().forEach((t) {
        _pc?.addTrack(t, _localStream!);
      });
      if (mounted) setState(() {});
    } catch (e) {
      setState(() => _status = 'Camera/mic error: $e');
    }
  }

  // ── Controls ──────────────────────────────────────────────────────────────

  void _toggleMic() {
    _localStream?.getAudioTracks().forEach((t) {
      t.enabled = !_micOn;
    });
    setState(() => _micOn = !_micOn);
  }

  void _toggleCam() {
    _localStream?.getVideoTracks().forEach((t) {
      t.enabled = !_camOn;
    });
    setState(() => _camOn = !_camOn);
  }

  Future<void> _endCall() async {
    _signaling.callEnd();
    await context.read<RoomProvider>().leaveRoom(widget.room.id);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Future<void> dispose() async {
    _sigSub?.cancel();
    _localStream?.dispose();
    _pc?.close();
    _localRenderer.dispose();
    _remoteRenderer.dispose();
    await _signaling.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isVideo = widget.room.roomType == 'video';

    return AppScaffold(
      appBar: AppBar(
        title: Text('Room ${widget.room.roomId}'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Status bar
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              color: Colors.black26,
              child: Row(
                children: [
                  Icon(
                    _connected ? Icons.circle : Icons.circle_outlined,
                    size: 12,
                    color: _connected ? Colors.green : Colors.orange,
                  ),
                  const SizedBox(width: 8),
                  Text(_status,
                      style: const TextStyle(
                          color: Colors.white70, fontSize: 13)),
                ],
              ),
            ),

            // Video area
            if (isVideo) ...[
              Expanded(
                child: Stack(
                  children: [
                    // Remote video (full screen)
                    RTCVideoView(
                      _remoteRenderer,
                      objectFit: RTCVideoViewObjectFit
                          .RTCVideoViewObjectFitCover,
                    ),
                    // Local video (pip)
                    Positioned(
                      bottom: 12,
                      right: 12,
                      width: 110,
                      height: 150,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: RTCVideoView(
                          _localRenderer,
                          mirror: true,
                          objectFit: RTCVideoViewObjectFit
                              .RTCVideoViewObjectFitCover,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ] else ...[
              // Audio call UI
              const Expanded(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircleAvatar(
                        radius: 60,
                        backgroundColor: Color(0xFF0F766E),
                        child: Icon(Icons.person,
                            size: 60, color: Colors.white),
                      ),
                      SizedBox(height: 20),
                      Text('Audio Call',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
              ),
            ],

            // Controls
            _ControlBar(
              micOn: _micOn,
              camOn: _camOn,
              isVideo: isVideo,
              onMic: _toggleMic,
              onCam: _toggleCam,
              onEnd: _endCall,
            ),
          ],
        ),
      ),
    );
  }
}

class _ControlBar extends StatelessWidget {
  const _ControlBar({
    required this.micOn,
    required this.camOn,
    required this.isVideo,
    required this.onMic,
    required this.onCam,
    required this.onEnd,
  });

  final bool micOn, camOn, isVideo;
  final VoidCallback onMic, onCam, onEnd;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      color: Colors.black38,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _CtrlBtn(
            icon: micOn ? Icons.mic : Icons.mic_off,
            label: micOn ? 'Mute' : 'Unmute',
            color: micOn ? Colors.white24 : Colors.orange,
            onTap: onMic,
          ),
          if (isVideo)
            _CtrlBtn(
              icon: camOn ? Icons.videocam : Icons.videocam_off,
              label: camOn ? 'Camera' : 'Cam Off',
              color: camOn ? Colors.white24 : Colors.orange,
              onTap: onCam,
            ),
          _CtrlBtn(
            icon: Icons.call_end,
            label: 'End',
            color: Colors.redAccent,
            onTap: onEnd,
          ),
        ],
      ),
    );
  }
}

class _CtrlBtn extends StatelessWidget {
  const _CtrlBtn({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 28,
            backgroundColor: color,
            child: Icon(icon, color: Colors.white, size: 28),
          ),
          const SizedBox(height: 4),
          Text(label,
              style:
                  const TextStyle(color: Colors.white70, fontSize: 12)),
        ],
      ),
    );
  }
}
