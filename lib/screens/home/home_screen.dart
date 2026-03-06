import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../providers/auth_provider.dart';
import '../../providers/room_provider.dart';
import '../../providers/stream_provider.dart' as sp;
import '../profile/profile_screen.dart';
import '../rooms/rooms_screen.dart';
import '../streaming/streams_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  static const routeName = '/home';

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  void initState() {
    super.initState();
    // Pre-load data in background
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<RoomProvider>().loadRooms();
      context.read<sp.StreamProvider>().loadStreams(liveOnly: true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final user = context.select<AuthProvider, dynamic>((a) => a.user);
    final liveCount = context
        .select<sp.StreamProvider, int>((s) => s.liveStreams.length);

    return AppScaffold(
      appBar: AppBar(
        title: Text('Hey, ${user?.displayName ?? 'Friend'} 👋',
            style: const TextStyle(color: Colors.white)),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.account_circle, color: Colors.white),
            onPressed: () =>
                Navigator.pushNamed(context, ProfileScreen.routeName),
          ),
          TextButton(
            onPressed: () => context.read<AuthProvider>().logout(),
            child: const Text('Logout',
                style: TextStyle(color: Colors.white70)),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const FadeSlideIn(
                child: Text(
                  'What do you want to do?',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: GridView.count(
                  crossAxisCount: 2,
                  mainAxisSpacing: 14,
                  crossAxisSpacing: 14,
                  childAspectRatio: 1.0,
                  children: [
                    FeatureTile(
                      title: 'Video Call',
                      icon: Icons.video_call_rounded,
                      color: const Color(0xFF8B1E3F),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const RoomsScreen(type: 'video'),
                        ),
                      ),
                    ),
                    FeatureTile(
                      title: 'Audio Call',
                      icon: Icons.call_rounded,
                      color: const Color(0xFF0F766E),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const RoomsScreen(type: 'audio'),
                        ),
                      ),
                    ),
                    FeatureTile(
                      title: 'Live Streams',
                      icon: Icons.live_tv_rounded,
                      color: const Color(0xFF7C3AED),
                      badge: liveCount > 0 ? '$liveCount LIVE' : null,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const StreamsScreen(),
                        ),
                      ),
                    ),
                    FeatureTile(
                      title: 'Profile',
                      icon: Icons.person_rounded,
                      color: const Color(0xFFB08930),
                      onTap: () =>
                          Navigator.pushNamed(context, ProfileScreen.routeName),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
