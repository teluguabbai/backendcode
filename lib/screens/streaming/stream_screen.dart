import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../models/live_stream.dart';
import '../../models/stream_chat.dart';
import '../../providers/auth_provider.dart';
import '../../providers/stream_provider.dart' as sp;
import '../../services/api_service.dart';
import '../../services/signaling_service.dart';

/// Live stream screen — WebRTC video + real-time WebSocket chat.
///
/// Signaling flow (viewer-initiated, uses only standard message types):
///   1. Viewer joins signaling room → creates a receive-only offer → sends to streamer
///   2. Streamer receives offer → adds local tracks → sends answer
///   3. ICE candidates exchanged → video appears on viewer's screen
class StreamScreen extends StatefulWidget {
  const StreamScreen({super.key, required this.stream});
  final LiveStream stream;

  @override
  State<StreamScreen> createState() => _StreamScreenState();
}

class _StreamScreenState extends State<StreamScreen> {
  // Chat
  late StreamChatService _chat;
  StreamSubscription? _chatSub;
  final List<ChatMessage> _messages = [];
  final _msgCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  int _viewerCount = 0;
  bool _isOwner = false;

  // WebRTC signaling
  SignalingService? _signaling;
  StreamSubscription? _sigSub;

  // WebRTC peer connection & media
  RTCPeerConnection? _pc;
  MediaStream? _localStream;
  final _localRenderer = RTCVideoRenderer();
  final _remoteRenderer = RTCVideoRenderer();
  String? _peerUserId;
  bool _videoConnected = false;

  // Retry sending the viewer offer if the streamer doesn't answer in time
  Timer? _retryTimer;

  // Completer that resolves when the signaling WS is confirmed open
  // (own join_room echo received from server).
  Completer<void>? _wsReadyCompleter;

  // Completer that resolves when the owner's local camera stream is ready.
  Completer<void>? _localStreamReady;

  @override
  void initState() {
    super.initState();
    final myId = context.read<AuthProvider>().user?.id;
    _isOwner = widget.stream.streamer.id == myId;
    _viewerCount = widget.stream.viewerCount;
    _connect();
  }

  /// Refresh the access token only if needed, then open WebSocket connections.
  /// Called from initState as fire-and-forget.
  Future<void> _connect() async {
    // Only refresh if the token is missing or expiring within 5 min.
    // Skipping an unnecessary HTTP call saves 200-500 ms on mobile networks.
    if (!ApiService.instance.isAccessTokenFresh()) {
      await ApiService.instance.ensureFreshToken();
    }
    final token = ApiService.instance.accessToken ?? '';

    _chat = StreamChatService(streamId: widget.stream.id, token: token);
    _chat.connect();
    _chatSub = _chat.messages.listen(_onChatMessage);

    await _initWebRTC(token);
  }

  // ── WebRTC setup ─────────────────────────────────────────────────────────────

  Future<void> _initWebRTC(String token) async {
    await _localRenderer.initialize();
    await _remoteRenderer.initialize();

    // Create the WS-ready completer BEFORE starting the listener so we never
    // miss the join_room echo even on a very fast local connection.
    if (!_isOwner) _wsReadyCompleter = Completer<void>();

    // ── Key optimisation: start PC creation + ICE gathering NOW, in parallel
    // with the WebSocket handshake. By the time the offer/answer exchange
    // happens the ICE candidate pool is already filled.
    if (_isOwner) {
      unawaited(_startLocalPreview());
      unawaited(_createPeerConnection()); // pre-gather streamer candidates
    } else {
      unawaited(_createViewerPeerConnection()); // pre-gather viewer candidates
    }

    _signaling = SignalingService(roomId: widget.stream.id, token: token);
    _signaling!.connect();
    _sigSub = _signaling!.messages.listen(_onSignalingMessage);
    _signaling!.joinRoom();
    debugPrint('[Stream] joined room: ${widget.stream.id} isOwner=$_isOwner');

    if (!_isOwner) {
      // Wait for our own join_room echo (confirms WS is open and the server
      // processed our join). Falls back after 3 s in case it never arrives.
      try {
        await _wsReadyCompleter!.future.timeout(const Duration(seconds: 3));
      } catch (_) {}
      await _sendViewerOffer();
    }
  }

  /// Creates a receive-only peer connection for the viewer and pre-gathers
  /// ICE candidates so they are ready before the offer is even sent.
  Future<void> _createViewerPeerConnection() async {
    if (_pc != null) return; // already created (guard against double-call)
    await _createPeerConnection();
    await _pc!.addTransceiver(
      kind: RTCRtpMediaType.RTCRtpMediaTypeVideo,
      init: RTCRtpTransceiverInit(direction: TransceiverDirection.RecvOnly),
    );
    await _pc!.addTransceiver(
      kind: RTCRtpMediaType.RTCRtpMediaTypeAudio,
      init: RTCRtpTransceiverInit(direction: TransceiverDirection.RecvOnly),
    );
    debugPrint('[Stream] viewer PC pre-created, ICE gathering started');
  }

  /// Owner: capture camera/mic and show local preview.
  Future<void> _startLocalPreview() async {
    _localStreamReady = Completer<void>();
    try {
      _localStream = await navigator.mediaDevices.getUserMedia({
        'audio': {
          'echoCancellation': true,
          'noiseSuppression': true,
          'autoGainControl': true,
        },
        'video': {
          'facingMode': 'user',
          'width': {'ideal': 640, 'max': 1280},
          'height': {'ideal': 480, 'max': 720},
          'frameRate': {'ideal': 24, 'max': 30},
        },
      });
      if (mounted) setState(() => _localRenderer.srcObject = _localStream);
      if (!_localStreamReady!.isCompleted) _localStreamReady!.complete();
      debugPrint('[Stream] local camera ready');
    } catch (e) {
      debugPrint('[Stream] camera error: $e');
      if (!_localStreamReady!.isCompleted) _localStreamReady!.completeError(e);
    }
  }

  Future<void> _createPeerConnection() async {
    if (_pc != null) return;

    _pc = await createPeerConnection({
      'iceServers': [
        {'urls': 'stun:stun.l.google.com:19302'},
        {'urls': 'stun:stun1.l.google.com:19302'},
      ],
      'sdpSemantics': 'unified-plan',
      'bundlePolicy': 'max-bundle',
      'rtcpMuxPolicy': 'require',
      // Pre-gather ICE candidates so they're ready by the time offer/answer
      // is exchanged — dramatically reduces connection setup time.
      'iceCandidatePoolSize': 10,
    });

    _pc!.onIceCandidate = (c) {
      if (_peerUserId != null && c.candidate != null) {
        _signaling!.sendIceCandidate(c.toMap(), _peerUserId);
        debugPrint('[Stream] ICE candidate sent to $_peerUserId');
      }
    };

    _pc!.onConnectionState = (state) {
      debugPrint('[Stream] connection state: $state');
      if (mounted) {
        setState(() {
          _videoConnected =
              state == RTCPeerConnectionState.RTCPeerConnectionStateConnected;
        });
      }
    };

    _pc!.onTrack = (event) {
      debugPrint('[Stream] onTrack streams=${event.streams.length}');
      if (!_isOwner && event.streams.isNotEmpty && mounted) {
        _retryTimer?.cancel();
        setState(() {
          _remoteRenderer.srcObject = event.streams.first;
          _videoConnected = true;
        });
      }
    };
  }

  // ── Viewer: send offer (receive-only) to streamer ─────────────────────────

  Future<void> _sendViewerOffer() async {
    if (_videoConnected) return;
    debugPrint('[Stream] viewer sending offer → streamer ${widget.stream.streamer.id}');

    // Reuse the pre-created PC if available; recreate only when retrying
    // (i.e. _peerUserId is already set, meaning a previous offer was sent).
    if (_pc != null && _peerUserId != null) {
      // Retry path: close stale PC and create a fresh one with new ICE creds
      await _pc!.close();
      _pc = null;
      await _createViewerPeerConnection();
    } else if (_pc == null) {
      // No pre-created PC (shouldn't normally happen — create one now)
      await _createViewerPeerConnection();
    }
    // else: _pc is the pre-created PC with transceivers already added — use it

    _peerUserId = widget.stream.streamer.id;
    final offer = await _pc!.createOffer();
    await _pc!.setLocalDescription(offer);
    _signaling!.sendOffer(offer.toMap(), _peerUserId!);
    debugPrint('[Stream] viewer offer sent');

    // Retry in 5 s if the streamer hasn't answered yet
    _retryTimer?.cancel();
    _retryTimer = Timer(const Duration(seconds: 5), () {
      if (!_videoConnected && mounted) {
        debugPrint('[Stream] no answer yet — retrying offer');
        _sendViewerOffer();
      }
    });
  }

  // ── Signaling ─────────────────────────────────────────────────────────────

  Future<void> _onSignalingMessage(Map<String, dynamic> msg) async {
    final type = msg['type'] as String?;
    final myId = context.read<AuthProvider>().user?.id;
    debugPrint('[Stream] sig: $type | msg=$msg');

    switch (type) {
      // When another user joins this room, the server echoes join_room to the group.
      case 'join_room':
      case 'user_joined':
        final uid = (msg['user_id'] ?? msg['sender_id'])?.toString() ?? '';
        // Our own join_room echo = WebSocket is confirmed open and the server
        // has processed our join. Signal the WS-ready completer so the viewer
        // can send its offer immediately instead of waiting a fixed delay.
        if (uid == myId && !_isOwner) {
          if (_wsReadyCompleter?.isCompleted == false) {
            _wsReadyCompleter!.complete();
          }
          break;
        }
        if (uid == myId || uid.isEmpty) break;
        debugPrint('[Stream] peer joined: $uid isOwner=$_isOwner');
        if (!_isOwner && uid == widget.stream.streamer.id) {
          // Streamer just joined — send viewer offer immediately
          await _sendViewerOffer();
        }

      // Streamer receives viewer's offer → answers with local stream tracks
      case 'offer':
        final target = msg['target']?.toString();
        debugPrint('[Stream] offer target=$target myId=$myId isOwner=$_isOwner');
        if (_isOwner && (target == null || target == myId)) {
          final viewerId =
              (msg['sender_id'] ?? msg['user_id'])?.toString();
          debugPrint('[Stream] streamer handling offer from viewer $viewerId');

          // Reuse pre-created PC for the first viewer; only close/recreate
          // when switching to a new viewer (previous session already exists).
          if (_pc != null && _peerUserId != null) {
            await _pc!.close();
            _pc = null;
          }
          if (_pc == null) await _createPeerConnection();
          _peerUserId = viewerId;

          // Wait for the local camera to be ready (in case the offer arrived
          // before getUserMedia finished — max 5 s before giving up).
          if (_localStream == null && _localStreamReady != null) {
            try {
              await _localStreamReady!.future
                  .timeout(const Duration(seconds: 5));
            } catch (_) {}
          }

          // Add local video/audio tracks so the viewer receives them
          if (_localStream != null) {
            for (final track in _localStream!.getTracks()) {
              await _pc!.addTrack(track, _localStream!);
            }
          } else {
            debugPrint('[Stream] WARNING: localStream is null — viewer will get blank video');
          }

          final sdpMap = msg['sdp'] as Map<String, dynamic>;
          await _pc!.setRemoteDescription(RTCSessionDescription(
              sdpMap['sdp'] as String, sdpMap['type'] as String));
          final answer = await _pc!.createAnswer();
          await _pc!.setLocalDescription(answer);
          if (viewerId != null) {
            _signaling!.sendAnswer(answer.toMap(), viewerId);
            debugPrint('[Stream] streamer sent answer to $viewerId');
          }
        }

      // Viewer receives streamer's answer
      case 'answer':
        final target = msg['target']?.toString();
        debugPrint('[Stream] answer target=$target myId=$myId isOwner=$_isOwner');
        if (!_isOwner && (target == null || target == myId)) {
          final sdpMap = msg['sdp'] as Map<String, dynamic>;
          await _pc?.setRemoteDescription(RTCSessionDescription(
              sdpMap['sdp'] as String, sdpMap['type'] as String));
          debugPrint('[Stream] viewer applied answer');
        }

      case 'ice_candidate':
        final target = msg['target']?.toString();
        if (target == null || target == myId) {
          final c = msg['candidate'] as Map<String, dynamic>;
          await _pc?.addCandidate(RTCIceCandidate(
            c['candidate'] as String?,
            c['sdpMid'] as String?,
            c['sdpMLineIndex'] as int?,
          ));
        }

      case 'ws_closed':
        debugPrint('[Stream] signaling WS closed');
      case 'ws_error':
        debugPrint('[Stream] signaling WS error: ${msg['message']}');
    }
  }

  // ── Chat ──────────────────────────────────────────────────────────────────

  void _onChatMessage(Map<String, dynamic> msg) {
    final type = msg['type'] as String?;
    final myId = context.read<AuthProvider>().user?.id ?? '';

    if (type == 'chat_message') {
      setState(() => _messages.add(ChatMessage.fromWsEvent(msg, myId)));
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollCtrl.hasClients) {
          _scrollCtrl.animateTo(
            _scrollCtrl.position.maxScrollExtent,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
          );
        }
      });
    } else if (type == 'viewer_count') {
      setState(() => _viewerCount = msg['count'] as int? ?? _viewerCount);
    }
  }

  void _sendMessage() {
    final text = _msgCtrl.text.trim();
    if (text.isEmpty) return;
    _chat.sendMessage(text);
    _msgCtrl.clear();
  }

  Future<void> _toggleStream() async {
    final prov = context.read<sp.StreamProvider>();
    if (widget.stream.isLive) {
      await prov.stopStream(widget.stream.id);
    } else {
      await prov.startStream(widget.stream.id);
    }
    if (!mounted) return;
    showSnack(context,
        widget.stream.isLive ? 'Stream stopped.' : 'You are live!');
  }

  // ── Dispose ───────────────────────────────────────────────────────────────

  @override
  Future<void> dispose() async {
    _retryTimer?.cancel();
    _chatSub?.cancel();
    _sigSub?.cancel();
    _localStream?.dispose();
    _pc?.close();
    _localRenderer.dispose();
    _remoteRenderer.dispose();
    await _chat.dispose();
    await _signaling?.dispose();
    _msgCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final isLive = context.select<sp.StreamProvider, bool>(
            (p) => p.streams.any((s) => s.id == widget.stream.id && s.isLive))
        || widget.stream.isLive;

    return AppScaffold(
      appBar: AppBar(
        title: Text(widget.stream.title),
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: Colors.white,
        actions: [
          Row(
            children: [
              const Icon(Icons.visibility, size: 16, color: Colors.white54),
              const SizedBox(width: 4),
              Text('$_viewerCount',
                  style: const TextStyle(color: Colors.white54, fontSize: 13)),
              const SizedBox(width: 12),
              if (isLive)
                Container(
                  margin: const EdgeInsets.only(right: 12),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(8),
                    border:
                        Border.all(color: Colors.red.withValues(alpha: 0.6)),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.circle, size: 8, color: Colors.red),
                      SizedBox(width: 4),
                      Text('LIVE',
                          style: TextStyle(
                              color: Colors.red,
                              fontSize: 11,
                              fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            _VideoArea(
              isOwner: _isOwner,
              isLive: isLive,
              localRenderer: _localRenderer,
              remoteRenderer: _remoteRenderer,
              localStream: _localStream,
              videoConnected: _videoConnected,
              onToggleStream: _toggleStream,
            ),

            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: const Color(0xFF7C3AED),
                    child: Text(
                      widget.stream.streamer.displayName.isNotEmpty
                          ? widget.stream.streamer.displayName[0].toUpperCase()
                          : '?',
                      style: const TextStyle(color: Colors.white),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.stream.streamer.displayName,
                            style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold)),
                        Text(widget.stream.description,
                            style: const TextStyle(
                                color: Colors.white54, fontSize: 12),
                            overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const Divider(color: Colors.white12, height: 1),

            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                children: [
                  Icon(Icons.chat_bubble_outline,
                      size: 16, color: Colors.white54),
                  SizedBox(width: 6),
                  Text('Live Chat',
                      style: TextStyle(color: Colors.white54, fontSize: 13)),
                ],
              ),
            ),

            Expanded(
              child: _messages.isEmpty
                  ? const Center(
                      child: Text('No messages yet. Say hi!',
                          style: TextStyle(color: Colors.white38)))
                  : ListView.builder(
                      controller: _scrollCtrl,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 4),
                      itemCount: _messages.length,
                      itemBuilder: (_, i) => _ChatBubble(msg: _messages[i]),
                    ),
            ),

            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _msgCtrl,
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          hintText: 'Say something…',
                          hintStyle: const TextStyle(color: Colors.white38),
                          filled: true,
                          fillColor: Colors.white.withValues(alpha: 0.1),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: BorderSide.none,
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 10),
                        ),
                        onSubmitted: (_) => _sendMessage(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    CircleAvatar(
                      backgroundColor: const Color(0xFF1D4E89),
                      child: IconButton(
                        icon: const Icon(Icons.send, color: Colors.white),
                        onPressed: _sendMessage,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Video area ────────────────────────────────────────────────────────────────

class _VideoArea extends StatelessWidget {
  const _VideoArea({
    required this.isOwner,
    required this.isLive,
    required this.localRenderer,
    required this.remoteRenderer,
    required this.localStream,
    required this.videoConnected,
    required this.onToggleStream,
  });

  final bool isOwner;
  final bool isLive;
  final RTCVideoRenderer localRenderer;
  final RTCVideoRenderer remoteRenderer;
  final MediaStream? localStream;
  final bool videoConnected;
  final VoidCallback onToggleStream;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 220,
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (isOwner && localStream != null)
            RTCVideoView(localRenderer,
                mirror: true,
                objectFit:
                    RTCVideoViewObjectFit.RTCVideoViewObjectFitCover)
          else if (!isOwner && videoConnected)
            RTCVideoView(remoteRenderer,
                objectFit:
                    RTCVideoViewObjectFit.RTCVideoViewObjectFitCover)
          else
            _Placeholder(isLive: isLive, isOwner: isOwner),

          if (isOwner)
            Positioned(
              bottom: 12,
              right: 12,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: isLive ? Colors.redAccent : Colors.green,
                ),
                icon: Icon(isLive ? Icons.stop : Icons.play_arrow),
                label: Text(isLive ? 'Stop Stream' : 'Go Live'),
                onPressed: onToggleStream,
              ),
            ),
        ],
      ),
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.isLive, required this.isOwner});
  final bool isLive;
  final bool isOwner;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.live_tv, size: 56, color: Colors.white30),
          const SizedBox(height: 8),
          Text(
            isLive ? 'Connecting to stream…' : 'Stream is offline',
            style: TextStyle(
              color: isLive ? Colors.greenAccent : Colors.white38,
              fontSize: 16,
            ),
          ),
          if (!isLive && !isOwner)
            const Text('Waiting for streamer to go live…',
                style: TextStyle(color: Colors.white24, fontSize: 12)),
        ],
      ),
    );
  }
}

// ── Chat bubble ───────────────────────────────────────────────────────────────

class _ChatBubble extends StatelessWidget {
  const _ChatBubble({required this.msg});
  final ChatMessage msg;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: msg.isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 280),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: msg.isMe
                ? const Color(0xFF1D4E89)
                : Colors.white.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment:
                msg.isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              if (!msg.isMe)
                Text(msg.sender,
                    style: const TextStyle(
                        color: Colors.white60,
                        fontSize: 11,
                        fontWeight: FontWeight.bold)),
              Text(msg.message,
                  style: TextStyle(
                      color: msg.isMe
                          ? Colors.white
                          : Colors.white.withValues(alpha: 0.9))),
            ],
          ),
        ),
      ),
    );
  }
}
