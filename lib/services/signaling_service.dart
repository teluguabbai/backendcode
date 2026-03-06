import 'dart:async';
import 'dart:convert';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../core/constants.dart';

/// Manages the WebSocket connection to the Django Channels signaling server.
///
/// Usage:
///   final svc = SignalingService(roomId: '...', token: '...');
///   svc.messages.listen((msg) { ... });
///   svc.send({'type': 'offer', 'sdp': ..., 'target': ...});
///   await svc.dispose();
class SignalingService {
  SignalingService({required this.roomId, required this.token});

  final String roomId;
  final String token;

  WebSocketChannel? _channel;
  final _controller = StreamController<Map<String, dynamic>>.broadcast();

  Stream<Map<String, dynamic>> get messages => _controller.stream;

  bool _connected = false;
  bool get isConnected => _connected;

  void connect() {
    final uri = Uri.parse(AppConstants.signalingWs(roomId, token));
    _channel = WebSocketChannel.connect(uri);
    _connected = true;

    _channel!.stream.listen(
      (raw) {
        try {
          final data = jsonDecode(raw as String) as Map<String, dynamic>;
          _controller.add(data);
        } catch (_) {}
      },
      onDone: () {
        _connected = false;
        _controller.add({'type': 'ws_closed'});
      },
      onError: (e) {
        _connected = false;
        _controller.add({'type': 'ws_error', 'message': e.toString()});
      },
    );
  }

  void send(Map<String, dynamic> message) {
    if (_channel != null && _connected) {
      _channel!.sink.add(jsonEncode(message));
    }
  }

  void joinRoom() => send({'type': 'join_room'});
  void leaveRoom() => send({'type': 'leave_room'});
  void callEnd() => send({'type': 'call_end'});

  void sendOffer(Map<String, dynamic> sdp, String? targetUserId) =>
      send({'type': 'offer', 'sdp': sdp, if (targetUserId != null) 'target': targetUserId});

  void sendAnswer(Map<String, dynamic> sdp, String targetUserId) =>
      send({'type': 'answer', 'sdp': sdp, 'target': targetUserId});

  void sendIceCandidate(Map<String, dynamic> candidate, String? targetUserId) =>
      send({'type': 'ice_candidate', 'candidate': candidate, if (targetUserId != null) 'target': targetUserId});

  Future<void> dispose() async {
    _connected = false;
    await _channel?.sink.close();
    await _controller.close();
  }
}

/// Manages the WebSocket connection to the live stream chat.
class StreamChatService {
  StreamChatService({required this.streamId, required this.token});

  final String streamId;
  final String token;

  WebSocketChannel? _channel;
  final _controller = StreamController<Map<String, dynamic>>.broadcast();

  Stream<Map<String, dynamic>> get messages => _controller.stream;
  bool _connected = false;
  bool get isConnected => _connected;

  void connect() {
    final uri = Uri.parse(AppConstants.streamChatWs(streamId, token));
    _channel = WebSocketChannel.connect(uri);
    _connected = true;

    _channel!.stream.listen(
      (raw) {
        try {
          final data = jsonDecode(raw as String) as Map<String, dynamic>;
          _controller.add(data);
        } catch (_) {}
      },
      onDone: () {
        _connected = false;
        _controller.add({'type': 'ws_closed'});
      },
      onError: (e) {
        _connected = false;
        _controller.add({'type': 'ws_error', 'message': e.toString()});
      },
    );
  }

  void sendMessage(String text) {
    if (_channel != null && _connected) {
      _channel!.sink.add(jsonEncode({'type': 'chat', 'message': text}));
    }
  }

  Future<void> dispose() async {
    _connected = false;
    await _channel?.sink.close();
    await _controller.close();
  }
}
