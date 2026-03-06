class ChatMessage {
  final String id;
  final String message;
  final String senderId;
  final String sender;
  final DateTime timestamp;
  final bool isMe;

  const ChatMessage({
    required this.id,
    required this.message,
    required this.senderId,
    required this.sender,
    required this.timestamp,
    required this.isMe,
  });

  /// Build from a WebSocket event payload.
  /// The backend may send 'sender' as a plain String or as a nested object.
  factory ChatMessage.fromWsEvent(Map<String, dynamic> j, String myUserId) {
    final raw = j['sender'];
    final senderName = raw is Map
        ? (raw['username'] as String? ?? raw['display_name'] as String? ?? '')
        : raw as String? ?? '';
    final rawId = j['sender_id'];
    final senderId = rawId?.toString() ?? '';
    return ChatMessage(
      id: j['message_id'] as String? ?? '',
      message: j['message'] as String? ?? '',
      senderId: senderId,
      sender: senderName,
      timestamp: j['timestamp'] != null
          ? DateTime.parse(j['timestamp'] as String)
          : DateTime.now(),
      isMe: senderId == myUserId,
    );
  }
}
