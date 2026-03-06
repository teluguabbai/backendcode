import 'package:flutter/foundation.dart';
import '../models/room.dart';
import '../services/api_service.dart';
import '../services/room_service.dart';

class RoomProvider extends ChangeNotifier {
  final _service = RoomService.instance;

  List<Room> _rooms = [];
  Room? _currentRoom;
  List<RoomParticipant> _participants = [];
  bool _loading = false;
  String? _error;
  Map<String, dynamic>? _iceConfig;

  List<Room> get rooms => _rooms;
  Room? get currentRoom => _currentRoom;
  List<RoomParticipant> get participants => _participants;
  bool get loading => _loading;
  String? get error => _error;
  Map<String, dynamic>? get iceConfig => _iceConfig;

  Future<void> loadRooms({String? type, String? status}) async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      _rooms = await _service.listRooms(type: type, status: status);
    } on ApiException catch (e) {
      _error = e.message;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<Room?> createRoom({
    String roomType = 'video',
    int maxParticipants = 10,
    bool isPrivate = false,
  }) async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final room = await _service.createRoom(
        roomType: roomType,
        maxParticipants: maxParticipants,
        isPrivate: isPrivate,
      );
      _rooms.insert(0, room);
      _loading = false;
      notifyListeners();
      return room;
    } on ApiException catch (e) {
      _error = e.message;
      _loading = false;
      notifyListeners();
      return null;
    }
  }

  Future<Room?> joinRoom(String id) async {
    try {
      final room = await _service.joinRoom(id);
      _currentRoom = room;
      await loadParticipants(id);
      notifyListeners();
      return room;
    } on ApiException catch (e) {
      _error = e.message;
      notifyListeners();
      return null;
    }
  }

  Future<void> leaveRoom(String id) async {
    try {
      await _service.leaveRoom(id);
      _currentRoom = null;
      _participants = [];
      notifyListeners();
    } on ApiException catch (e) {
      _error = e.message;
      notifyListeners();
    }
  }

  Future<void> endRoom(String id) async {
    try {
      await _service.endRoom(id);
      _currentRoom = null;
      _participants = [];
      notifyListeners();
    } catch (_) {}
  }

  Future<void> loadParticipants(String id) async {
    try {
      _participants = await _service.getParticipants(id);
      notifyListeners();
    } catch (_) {}
  }

  Future<void> loadIceConfig() async {
    try {
      _iceConfig = await _service.getWebRTCConfig();
      notifyListeners();
    } catch (_) {}
  }

  void setCurrentRoom(Room? room) {
    _currentRoom = room;
    notifyListeners();
  }
}
