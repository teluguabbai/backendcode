import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../models/live_stream.dart';
import '../../providers/auth_provider.dart';
import '../../providers/stream_provider.dart' as sp;
import 'stream_screen.dart';

class StreamsScreen extends StatefulWidget {
  const StreamsScreen({super.key});

  @override
  State<StreamsScreen> createState() => _StreamsScreenState();
}

class _StreamsScreenState extends State<StreamsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tab;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 2, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<sp.StreamProvider>().loadStreams();
    });
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  Future<void> _createStream() async {
    final titleCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF1C2541),
        title: const Text('New Stream', style: TextStyle(color: Colors.white)),
        content: TextField(
          controller: titleCtrl,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            hintText: 'Stream title',
            hintStyle: TextStyle(color: Colors.white38),
            enabledBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: Colors.white30)),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel',
                  style: TextStyle(color: Colors.white54))),
          ElevatedButton(
              style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1D4E89)),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Create')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final prov = context.read<sp.StreamProvider>();
    final stream = await prov.createStream(title: titleCtrl.text.trim());
    if (!mounted || stream == null) {
      showSnack(context, prov.error ?? 'Failed', error: true);
      return;
    }
    // Show stream key once
    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF1C2541),
        title: const Text('Stream Created',
            style: TextStyle(color: Colors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Your stream key (save it — shown once):',
                style: TextStyle(color: Colors.white70, fontSize: 13)),
            const SizedBox(height: 8),
            SelectableText(stream.streamKey ?? 'N/A',
                style: const TextStyle(
                    color: Colors.greenAccent,
                    fontFamily: 'monospace',
                    fontSize: 13)),
          ],
        ),
        actions: [
          ElevatedButton(
              style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1D4E89)),
              onPressed: () => Navigator.pop(context),
              child: const Text('Got it')),
        ],
      ),
    );

    if (mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => StreamScreen(stream: stream)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final prov = context.watch<sp.StreamProvider>();
    final myId =
        context.select<AuthProvider, String?>((a) => a.user?.id);

    final liveStreams = prov.liveStreams;
    final myStreams = prov.streams
        .where((s) => s.streamer.id == myId)
        .toList();

    return AppScaffold(
      appBar: AppBar(
        title: const Text('Live Streams'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => prov.loadStreams(),
          ),
        ],
        bottom: TabBar(
          controller: _tab,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white38,
          indicatorColor: const Color(0xFF1D4E89),
          tabs: const [
            Tab(text: 'LIVE NOW'),
            Tab(text: 'MY STREAMS'),
          ],
        ),
      ),
      fab: FloatingActionButton.extended(
        backgroundColor: const Color(0xFF7C3AED),
        icon: const Icon(Icons.live_tv),
        label: const Text('Go Live'),
        onPressed: _createStream,
      ),
      body: SafeArea(
        child: prov.loading
            ? const Center(
                child: CircularProgressIndicator(color: Colors.white))
            : TabBarView(
                controller: _tab,
                children: [
                  _StreamList(
                    streams: liveStreams,
                    emptyMsg: 'No live streams right now.',
                    myId: myId,
                  ),
                  _StreamList(
                    streams: myStreams,
                    emptyMsg: 'You have no streams yet.',
                    myId: myId,
                    showControls: true,
                  ),
                ],
              ),
      ),
    );
  }
}

class _StreamList extends StatelessWidget {
  const _StreamList({
    required this.streams,
    required this.emptyMsg,
    required this.myId,
    this.showControls = false,
  });

  final List<LiveStream> streams;
  final String emptyMsg;
  final String? myId;
  final bool showControls;

  @override
  Widget build(BuildContext context) {
    if (streams.isEmpty) {
      return Center(
        child: Text(emptyMsg,
            style: const TextStyle(color: Colors.white54, fontSize: 16)),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: streams.length,
      itemBuilder: (_, i) => _StreamCard(
        stream: streams[i],
        myId: myId,
        showControls: showControls,
      ),
    );
  }
}

class _StreamCard extends StatelessWidget {
  const _StreamCard(
      {required this.stream, required this.myId, required this.showControls});

  final LiveStream stream;
  final String? myId;
  final bool showControls;

  @override
  Widget build(BuildContext context) {
    final isOwner = stream.streamer.id == myId;
    final prov = context.read<sp.StreamProvider>();

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: const Color(0xFF7C3AED),
                  child: Text(
                    stream.streamer.displayName.isNotEmpty
                        ? stream.streamer.displayName[0].toUpperCase()
                        : '?',
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        stream.title,
                        style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 15),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        stream.streamer.displayName,
                        style: const TextStyle(
                            color: Colors.white60, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                if (stream.isLive)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.red.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                          color: Colors.red.withValues(alpha: 0.6)),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.circle, size: 8, color: Colors.red),
                        SizedBox(width: 4),
                        Text('LIVE',
                            style: TextStyle(
                                color: Colors.red,
                                fontSize: 10,
                                fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.visibility, size: 14, color: Colors.white38),
                const SizedBox(width: 4),
                Text('${stream.viewerCount} viewers',
                    style:
                        const TextStyle(color: Colors.white38, fontSize: 12)),
                const Spacer(),
                // Watch button
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1D4E89),
                    foregroundColor: Colors.white,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    textStyle: const TextStyle(fontSize: 12),
                  ),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => StreamScreen(stream: stream)),
                  ),
                  child: Text(isOwner ? 'Manage' : 'Watch'),
                ),
                if (showControls && isOwner) ...[
                  const SizedBox(width: 6),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: stream.isLive
                          ? Colors.redAccent
                          : Colors.green,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      textStyle: const TextStyle(fontSize: 12),
                    ),
                    onPressed: () => stream.isLive
                        ? prov.stopStream(stream.id)
                        : prov.startStream(stream.id),
                    child: Text(stream.isLive ? 'Stop' : 'Go Live'),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
