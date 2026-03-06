import 'user.dart';

class Room {
  final String id;
  final String roomId;
  final User host;
  final String roomType; // audio | video | streaming
  final String status;   // waiting | active | ended
  final int maxParticipants;
  final bool isPrivate;
  final int participantCount;
  final DateTime createdAt;

  const Room({
    required this.id,
    required this.roomId,
    required this.host,
    required this.roomType,
    required this.status,
    required this.maxParticipants,
    required this.isPrivate,
    required this.participantCount,
    required this.createdAt,
  });

  factory Room.fromJson(Map<String, dynamic> j) => Room(
        id: j['id'].toString(),
        roomId: j['room_id'] as String,
        host: User.fromJson(j['host'] as Map<String, dynamic>),
        roomType: j['room_type'] as String,
        status: j['status'] as String,
        maxParticipants: j['max_participants'] as int,
        isPrivate: j['is_private'] as bool? ?? false,
        participantCount: j['participant_count'] as int? ?? 0,
        createdAt: DateTime.parse(j['created_at'] as String),
      );

  bool get isActive => status == 'active';
  bool get isWaiting => status == 'waiting';
  bool get hasEnded => status == 'ended';
}

class RoomParticipant {
  final String id;
  final User user;
  final DateTime joinedAt;
  final bool isActive;

  const RoomParticipant({
    required this.id,
    required this.user,
    required this.joinedAt,
    required this.isActive,
  });

  factory RoomParticipant.fromJson(Map<String, dynamic> j) => RoomParticipant(
        id: j['id'].toString(),
        user: User.fromJson(j['user'] as Map<String, dynamic>),
        joinedAt: DateTime.parse(j['joined_at'] as String),
        isActive: j['is_active'] as bool? ?? true,
      );
}
