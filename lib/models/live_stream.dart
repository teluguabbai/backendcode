import 'user.dart';

class LiveStream {
  final String id;
  final User streamer;
  final String title;
  final String description;
  final String? thumbnail;
  final bool isLive;
  final int viewerCount;
  final int maxViewers;
  final DateTime? startedAt;
  final DateTime? endedAt;
  final DateTime createdAt;
  // Only present on creation response
  final String? streamKey;

  const LiveStream({
    required this.id,
    required this.streamer,
    required this.title,
    required this.description,
    this.thumbnail,
    required this.isLive,
    required this.viewerCount,
    required this.maxViewers,
    this.startedAt,
    this.endedAt,
    required this.createdAt,
    this.streamKey,
  });

  factory LiveStream.fromJson(Map<String, dynamic> j) => LiveStream(
        id: j['id'] as String,
        streamer: User.fromJson(j['streamer'] as Map<String, dynamic>),
        title: j['title'] as String,
        description: j['description'] as String? ?? '',
        thumbnail: j['thumbnail'] as String?,
        isLive: j['is_live'] as bool? ?? false,
        viewerCount: j['viewer_count'] as int? ?? 0,
        maxViewers: j['max_viewers'] as int? ?? 0,
        startedAt: j['started_at'] != null
            ? DateTime.tryParse(j['started_at'] as String)
            : null,
        endedAt: j['ended_at'] != null
            ? DateTime.tryParse(j['ended_at'] as String)
            : null,
        createdAt: DateTime.parse(j['created_at'] as String),
        streamKey: j['stream_key'] as String?,
      );
}
