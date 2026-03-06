import '../core/constants.dart';
import '../models/room.dart';
import 'api_service.dart';

class RoomService {
  RoomService._();
  static final RoomService instance = RoomService._();

  final _api = ApiService.instance;

  Future<List<Room>> listRooms({String? type, String? status}) async {
    var url = AppConstants.rooms;
    final params = <String>[];
    if (type != null) params.add('type=$type');
    if (status != null) params.add('status=$status');
    if (params.isNotEmpty) url += '?${params.join('&')}';

    final res = await _api.get(url);
    final list = ApiService.decodeList(res);
    return list
        .map((e) => Room.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<Room> createRoom({
    String roomType = 'video',
    int maxParticipants = 10,
    bool isPrivate = false,
  }) async {
    final res = await _api.post(AppConstants.rooms, {
      'room_type': roomType,
      'max_participants': maxParticipants,
      'is_private': isPrivate,
    });
    return Room.fromJson(ApiService.decode(res));
  }

  Future<Room> getRoom(String id) async {
    final res = await _api.get('${AppConstants.rooms}$id/');
    return Room.fromJson(ApiService.decode(res));
  }

  Future<Room> joinRoom(String id) async {
    final res = await _api.post('${AppConstants.rooms}$id/join/', {});
    return Room.fromJson(ApiService.decode(res));
  }

  Future<void> leaveRoom(String id) async {
    await _api.post('${AppConstants.rooms}$id/leave/', {});
  }

  Future<void> endRoom(String id) async {
    await _api.post('${AppConstants.rooms}$id/end/', {});
  }

  Future<List<RoomParticipant>> getParticipants(String id) async {
    final res = await _api.get('${AppConstants.rooms}$id/participants/');
    final list = ApiService.decodeList(res);
    return list
        .map((e) => RoomParticipant.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<Map<String, dynamic>> getWebRTCConfig() async {
    final res = await _api.get(AppConstants.webrtcConfig);
    return ApiService.decode(res);
  }
}
