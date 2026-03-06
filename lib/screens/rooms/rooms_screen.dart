import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../models/room.dart';
import '../../providers/room_provider.dart';
import 'room_screen.dart';

class RoomsScreen extends StatefulWidget {
  const RoomsScreen({super.key, this.type});
  final String? type; // 'audio' | 'video' | null (all)

  @override
  State<RoomsScreen> createState() => _RoomsScreenState();
}

class _RoomsScreenState extends State<RoomsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context
          .read<RoomProvider>()
          .loadRooms(type: widget.type, status: 'active');
    });
  }

  Future<void> _createAndJoin() async {
    final prov = context.read<RoomProvider>();
    final room = await prov.createRoom(
      roomType: widget.type ?? 'video',
      maxParticipants: 10,
    );
    if (!mounted || room == null) return;
    _navigateToRoom(room);
  }

  Future<void> _joinRoom(Room room) async {
    final prov = context.read<RoomProvider>();
    final joined = await prov.joinRoom(room.id);
    if (!mounted || joined == null) {
      showSnack(context, prov.error ?? 'Could not join room', error: true);
      return;
    }
    _navigateToRoom(joined);
  }

  void _navigateToRoom(Room room) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => RoomScreen(room: room)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final prov = context.watch<RoomProvider>();
    final label = widget.type == 'audio' ? 'Audio' : 'Video';

    return AppScaffold(
      appBar: AppBar(
        title: Text('$label Rooms'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => prov.loadRooms(
                type: widget.type, status: 'active'),
          ),
        ],
      ),
      fab: FloatingActionButton.extended(
        backgroundColor: const Color(0xFF1D4E89),
        icon: const Icon(Icons.add),
        label: const Text('New Room'),
        onPressed: _createAndJoin,
      ),
      body: SafeArea(
        child: prov.loading
            ? const Center(
                child: CircularProgressIndicator(color: Colors.white))
            : prov.rooms.isEmpty
                ? _empty(label)
                : RefreshIndicator(
                    onRefresh: () =>
                        prov.loadRooms(type: widget.type, status: 'active'),
                    child: ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: prov.rooms.length,
                      itemBuilder: (_, i) =>
                          _RoomCard(room: prov.rooms[i], onJoin: _joinRoom),
                    ),
                  ),
      ),
    );
  }

  Widget _empty(String label) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.meeting_room_outlined,
                size: 64, color: Colors.white30),
            const SizedBox(height: 12),
            Text('No $label rooms yet.',
                style: const TextStyle(color: Colors.white54, fontSize: 16)),
            const SizedBox(height: 8),
            const Text('Tap + to create one.',
                style: TextStyle(color: Colors.white38)),
          ],
        ),
      );
}

class _RoomCard extends StatelessWidget {
  const _RoomCard({required this.room, required this.onJoin});
  final Room room;
  final void Function(Room) onJoin;

  @override
  Widget build(BuildContext context) {
    final typeColor = room.roomType == 'audio'
        ? const Color(0xFF0F766E)
        : const Color(0xFF8B1E3F);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: typeColor,
              child: Icon(
                room.roomType == 'audio'
                    ? Icons.call_rounded
                    : Icons.video_call_rounded,
                color: Colors.white,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Room ${room.roomId}',
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold),
                  ),
                  Text(
                    'Host: ${room.host.displayName}  •  '
                    '${room.participantCount}/${room.maxParticipants} participants',
                    style: const TextStyle(color: Colors.white60, fontSize: 12),
                  ),
                ],
              ),
            ),
            _statusChip(room.status),
            const SizedBox(width: 8),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1D4E89),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              onPressed: room.hasEnded ? null : () => onJoin(room),
              child: const Text('Join'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statusChip(String status) {
    final color = status == 'active'
        ? Colors.green
        : status == 'waiting'
            ? Colors.orange
            : Colors.grey;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.6)),
      ),
      child: Text(
        status.toUpperCase(),
        style: TextStyle(
            color: color, fontSize: 10, fontWeight: FontWeight.bold),
      ),
    );
  }
}
