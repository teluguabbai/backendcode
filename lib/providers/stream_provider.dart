import 'package:flutter/foundation.dart';
import '../models/live_stream.dart';
import '../services/api_service.dart';
import '../services/stream_service.dart';

class StreamProvider extends ChangeNotifier {
  final _service = StreamService.instance;

  List<LiveStream> _streams = [];
  LiveStream? _currentStream;
  bool _loading = false;
  String? _error;

  List<LiveStream> get streams => _streams;
  LiveStream? get currentStream => _currentStream;
  bool get loading => _loading;
  String? get error => _error;
  List<LiveStream> get liveStreams => _streams.where((s) => s.isLive).toList();

  Future<void> loadStreams({bool liveOnly = false}) async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      _streams = await _service.listStreams(liveOnly: liveOnly);
    } on ApiException catch (e) {
      _error = e.message;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<LiveStream?> createStream({
    required String title,
    String description = '',
  }) async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final stream = await _service.createStream(
          title: title, description: description);
      _streams.insert(0, stream);
      _loading = false;
      notifyListeners();
      return stream;
    } on ApiException catch (e) {
      _error = e.message;
      _loading = false;
      notifyListeners();
      return null;
    }
  }

  Future<void> startStream(String id) async {
    try {
      final updated = await _service.startStream(id);
      _replaceStream(updated);
      _currentStream = updated;
      notifyListeners();
    } on ApiException catch (e) {
      _error = e.message;
      notifyListeners();
    }
  }

  Future<void> stopStream(String id) async {
    try {
      final updated = await _service.stopStream(id);
      _replaceStream(updated);
      if (_currentStream?.id == id) _currentStream = updated;
      notifyListeners();
    } on ApiException catch (e) {
      _error = e.message;
      notifyListeners();
    }
  }

  Future<void> deleteStream(String id) async {
    try {
      await _service.deleteStream(id);
      _streams.removeWhere((s) => s.id == id);
      if (_currentStream?.id == id) _currentStream = null;
      notifyListeners();
    } catch (_) {}
  }

  void setCurrentStream(LiveStream? s) {
    _currentStream = s;
    notifyListeners();
  }

  void _replaceStream(LiveStream updated) {
    final idx = _streams.indexWhere((s) => s.id == updated.id);
    if (idx != -1) _streams[idx] = updated;
  }
}
