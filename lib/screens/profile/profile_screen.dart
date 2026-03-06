import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../models/user.dart';
import '../../providers/auth_provider.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  static const routeName = '/profile';

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _editing = false;
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _firstCtrl;
  late TextEditingController _lastCtrl;
  late TextEditingController _phoneCtrl;
  late TextEditingController _bioCtrl;

  @override
  void initState() {
    super.initState();
    final u = context.read<AuthProvider>().user;
    _firstCtrl = TextEditingController(text: u?.firstName ?? '');
    _lastCtrl  = TextEditingController(text: u?.lastName  ?? '');
    _phoneCtrl = TextEditingController(text: u?.phone     ?? '');
    _bioCtrl   = TextEditingController(text: u?.bio       ?? '');
  }

  @override
  void dispose() {
    for (final c in [_firstCtrl, _lastCtrl, _phoneCtrl, _bioCtrl]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final auth = context.read<AuthProvider>();
    final ok = await auth.updateProfile(
      firstName: _firstCtrl.text.trim(),
      lastName:  _lastCtrl.text.trim(),
      phone:     _phoneCtrl.text.trim(),
      bio:       _bioCtrl.text.trim(),
    );
    if (!mounted) return;
    if (ok) {
      setState(() => _editing = false);
      showSnack(context, 'Profile updated!');
    } else {
      showSnack(context, auth.error ?? 'Update failed', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.select<AuthProvider, User?>((a) => a.user);
    final loading = context.select<AuthProvider, bool>((a) => a.loading);

    return AppScaffold(
      appBar: AppBar(
        title: const Text('Profile'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: Colors.white,
        actions: [
          if (!_editing)
            IconButton(
              icon: const Icon(Icons.edit),
              onPressed: () => setState(() => _editing = true),
            )
          else
            IconButton(
              icon: const Icon(Icons.close),
              onPressed: () => setState(() => _editing = false),
            ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            // Avatar
            FadeSlideIn(
              child: Center(
                child: Stack(
                  children: [
                    CircleAvatar(
                      radius: 52,
                      backgroundColor: const Color(0xFF1D4E89),
                      child: Text(
                        (user?.displayName.isNotEmpty == true)
                            ? user!.displayName[0].toUpperCase()
                            : '?',
                        style: const TextStyle(
                            fontSize: 40,
                            color: Colors.white,
                            fontWeight: FontWeight.bold),
                      ),
                    ),
                    if (user?.isOnline == true)
                      const Positioned(
                        bottom: 4,
                        right: 4,
                        child: CircleAvatar(
                          radius: 8,
                          backgroundColor: Colors.green,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Center(
              child: Text(
                user?.username ?? '',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Center(
              child: Text(
                user?.email ?? '',
                style: const TextStyle(color: Colors.white54, fontSize: 14),
              ),
            ),
            const SizedBox(height: 20),

            if (!_editing) ...[
              _infoCard(Icons.badge_outlined, 'Name', user?.displayName ?? '-'),
              _infoCard(Icons.phone_outlined, 'Phone', user?.phone ?? '-'),
              _infoCard(Icons.info_outline, 'Bio', user?.bio ?? '-'),
              _infoCard(
                  Icons.circle,
                  'Status',
                  user?.isOnline == true ? '🟢 Online' : '⚫ Offline'),
            ] else ...[
              Form(
                key: _formKey,
                child: Column(
                  children: [
                    _editField(_firstCtrl, 'First name', Icons.badge_outlined),
                    const SizedBox(height: 12),
                    _editField(_lastCtrl, 'Last name', Icons.badge_outlined),
                    const SizedBox(height: 12),
                    _editField(_phoneCtrl, 'Phone', Icons.phone_outlined,
                        type: TextInputType.phone),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _bioCtrl,
                      maxLines: 3,
                      style: const TextStyle(color: Colors.white),
                      decoration: appInputDecoration('Bio', Icons.info_outline),
                    ),
                    const SizedBox(height: 20),
                    AppButton(
                      label: 'Save',
                      icon: Icons.check,
                      loading: loading,
                      onPressed: _save,
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _infoCard(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        child: ListTile(
          leading: Icon(icon, color: const Color(0xFFB08930)),
          title: Text(label,
              style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 12,
                  fontWeight: FontWeight.w600)),
          subtitle: Text(value,
              style: const TextStyle(color: Colors.white, fontSize: 15)),
        ),
      ),
    );
  }

  Widget _editField(
    TextEditingController ctrl,
    String label,
    IconData icon, {
    TextInputType type = TextInputType.text,
  }) {
    return TextFormField(
      controller: ctrl,
      keyboardType: type,
      style: const TextStyle(color: Colors.white),
      decoration: appInputDecoration(label, icon),
    );
  }
}
