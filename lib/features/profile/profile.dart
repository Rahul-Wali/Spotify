import '../discovery/discovery.dart';
import '../discovery/access.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import '../../shared/session.dart';
import '../../shared/widgets.dart';
import '../library/media.dart';
import '../../app/theme.dart';

class Profile extends ConsumerWidget {
  const Profile({super.key});
  @override
  Widget build(BuildContext c, WidgetRef ref) {
    final s = ref.watch(sessionProvider);
    void policy(String title, String text) => showDialog(
      context: c,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(child: Text(text)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
    Future<void> rename() async {
      String value = s.username;
      final name = await showDialog<String>(
        context: c,
        builder: (context) => AlertDialog(
          title: const Text('Edit display name'),
          content: TextFormField(
            initialValue: value,
            maxLength: 80,
            onChanged: (v) => value = v.trim(),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, value),
              child: const Text('Save'),
            ),
          ],
        ),
      );
      if (name != null && name.isNotEmpty) s.updateProfile(name, s.avatar);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Profile & settings')),
      body: SafeArea(
        child: ListView(
          children: [
            ListTile(
              leading: InkWell(
                onTap: () async {
                  final image = await pickArt(s);
                  if (image != null) s.updateProfile(s.username, image);
                },
                child: Semantics(
                  label: s.account == null
                      ? 'Choose photo'
                      : 'Upload public photo',
                  button: true,
                  child: s.avatar.isEmpty
                      ? const CircleAvatar(child: Icon(Icons.add_a_photo))
                      : Art(s.avatar, circle: true),
                ),
              ),
              title: label(s.username, size: 20),
              subtitle: Text(
                s.account?.client.auth.currentUser?.email ??
                    'Guest · On this device',
              ),
              trailing: action('Edit name', Icons.edit_outlined, rename),
            ),
            if (s.account != null)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Uploaded photos and playlist covers are public. Choose only images you can share.',
                  style: TextStyle(color: muted),
                ),
              ),
            heading('Listening activity'),
            ListTile(
              title: Text(
                '${s.recent.length} recent tracks · ${s.liked.length} liked',
              ),
              subtitle: Text(
                '${s.playlists.length} playlists · ${s.offline.length} downloads',
              ),
            ),
            const DiscoverySettings(),
            heading('Playback'),
            const ListTile(
              leading: Icon(Icons.dark_mode_outlined),
              title: Text('Appearance'),
              trailing: Text('Dark'),
            ),
            ListTile(
              title: const Text('Audio quality'),
              subtitle: const Text(
                'Data saver uses smaller streams where available.',
              ),
              trailing: DropdownButton<String>(
                value: s.quality,
                items: [
                  for (final q in ['Standard', 'Data saver'])
                    DropdownMenuItem(value: q, child: Text(q)),
                ],
                onChanged: (q) {
                  s.quality = q!;
                  s.updateSettings();
                },
              ),
            ),
            SwitchListTile(
              value: s.autoplay,
              onChanged: (v) {
                s.autoplay = v;
                s.updateSettings();
              },
              title: const Text('Autoplay'),
              subtitle: const Text('Continue to the next song in the queue.'),
            ),
            SwitchListTile(
              value: s.alerts,
              onChanged: (v) {
                s.alerts = v;
                s.updateSettings();
              },
              title: const Text('Download notices'),
              subtitle: const Text(
                'Show in-app alerts for completed downloads.',
              ),
            ),
            heading('Storage & privacy'),
            ListTile(
              title: const Text('Clear search history'),
              onTap: () {
                s.history.clear();
                ref.read(discoveryProvider)?.clear();
                s.updateSettings();
                s.message('Search history cleared.');
              },
            ),
            ListTile(
              title: const Text('Clear artwork cache'),
              onTap: () async {
                try {
                  await DefaultCacheManager().emptyCache();
                  PaintingBinding.instance.imageCache.clear();
                  s.message('Artwork cache cleared.');
                } catch (_) {
                  s.message('Could not clear cache.');
                }
              },
            ),
            ListTile(
              title: const Text('Privacy policy'),
              onTap: () => policy(
                'Privacy policy',
                'When YouTube discovery is enabled, Google receives online search terms and the device region. The key is stored on this device. Disconnect it in YouTube discovery. Google’s Privacy Policy applies. Guest preferences, library, queue and downloads are kept on this device. With a connected account, Supabase stores your email, profile, library, play activity, search history and preferences. Artwork uploads are publicly readable by URL. Playing streams or viewing artwork sends requests to the configured media hosts. Signing out switches accounts without deleting local data. Clear app storage to erase local data.',
              ),
            ),
            ListTile(
              title: const Text('Terms of use'),
              onTap: () => policy(
                'Terms of use',
                'By using YouTube discovery you agree to the YouTube Terms of Service. Use Pulse only for content you are authorized to access. Upload only artwork you may share publicly. Keep downloads for personal listening and respect the catalog owner’s terms. Demo artists are fictional and the samples are original instrumentals.',
              ),
            ),
            if (s.logout != null)
              ListTile(
                leading: const Icon(Icons.logout, color: danger),
                title: Text(
                  s.account == null ? 'Leave guest mode' : 'Sign out',
                ),
                onTap: () async {
                  try {
                    await s.logout!();
                  } catch (_) {
                    s.message('Sign out failed. Try again.');
                  }
                },
              ),
          ],
        ),
      ),
    );
  }
}
