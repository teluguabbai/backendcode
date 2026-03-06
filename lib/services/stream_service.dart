import '../core/constants.dart';
import '../models/live_stream.dart';
import 'api_service.dart';

class StreamService {
  StreamService._();
  static final StreamService instance = StreamService._();

  final _api = ApiService.instance;

  Future<List<LiveStream>> listStreams({bool liveOnly = false}) async {
    final url =
        liveOnly ? '${AppConstants.streams}?live=true' : AppConstants.streams;
    final res = await _api.get(url);
    final list = ApiService.decodeList(res);
    return list
        .map((e) => LiveStream.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<LiveStream> createStream({
    required String title,
    String description = '',
  }) async {
    final res = await _api.post(AppConstants.streams, {
      'title': title,
      'description': description,
    });
    return LiveStream.fromJson(ApiService.decode(res));
  }

  Future<LiveStream> getStream(String id) async {
    final res = await _api.get('${AppConstants.streams}$id/');
    return LiveStream.fromJson(ApiService.decode(res));
  }

  Future<LiveStream> startStream(String id) async {
    final res = await _api.post('${AppConstants.streams}$id/start/', {});
    return LiveStream.fromJson(ApiService.decode(res));
  }

  Future<LiveStream> stopStream(String id) async {
    final res = await _api.post('${AppConstants.streams}$id/stop/', {});
    return LiveStream.fromJson(ApiService.decode(res));
  }

  Future<void> deleteStream(String id) async {
    await _api.delete('${AppConstants.streams}$id/');
  }
}
