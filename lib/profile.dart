import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'avatars.dart';
import 'crop.dart';
import 'dashboard.dart';
import 'main.dart';
import 'motion.dart';
import 'profile_pages.dart';
import 'skeleton.dart';
import 'verify.dart';

String get uid => db.auth.currentUser!.id;

/// Lets the rider choose a picture and saves it. True if something was uploaded.
Future<bool> pickAndUpload(BuildContext context, String file,
    [ImageSource source = ImageSource.gallery]) async {
  try {
    final picked = await ImagePicker()
        .pickImage(source: source, maxWidth: 1600, imageQuality: 80);
    if (picked == null) return false;
    var bytes = await picked.readAsBytes();
    var type = picked.mimeType ?? 'image/jpeg';
    // The profile photo is cropped first; documents are sent whole.
    if (file == 'photo') {
      if (!context.mounted) return false;
      final cropped = await Navigator.push<Uint8List>(
          context, MaterialPageRoute(builder: (_) => CropPage(bytes: bytes)));
      if (cropped == null) return false;
      bytes = cropped;
      type = 'image/png';
    }
    await db.storage.from('rider-files').uploadBinary('$uid/$file', bytes,
        fileOptions: FileOptions(upsert: true, contentType: type));
    if (file == 'photo') {
      await db.from('rider_profiles').update({'avatar_path': '$uid/$file'}).eq('id', uid);
    }
    if (context.mounted) toast(context, 'Uploaded');
    return true;
  } on StorageException catch (e) {
    if (context.mounted) toast(context, e.message);
  } catch (_) {
    if (context.mounted) toast(context, 'That did not work. Try again.');
  }
  return false;
}

class Profile extends StatefulWidget {
  const Profile({super.key, this.onTab, this.onPhoto});
  final void Function(int)? onTab;
  final VoidCallback? onPhoto;
  @override
  State<Profile> createState() => _ProfileState();
}

/// The last loaded profile, so the screen appears at once when reopened.
class _Saved {
  _Saved(this.id, this.row, this.files, this.photo);

  final String id;
  final Map<String, dynamic> row;
  final Set<String> files;
  final String? photo;
}

class _ProfileState extends State<Profile> {
  static _Saved? saved;
  Map<String, dynamic>? me;
  Set<String> files = {};
  String? photo;
  String? error;

  @override
  void initState() {
    super.initState();
    final last = saved;
    if (last != null && last.id == db.auth.currentUser?.id) {
      me = last.row;
      files = last.files;
      photo = last.photo;
    }
    _load();
  }

  /// Refreshes quietly. [newPhoto] fetches a fresh link to the picture.
  Future<void> _load({bool newPhoto = false}) async {
    if (error != null) setState(() => error = null);
    try {
      final id = uid;
      final row = await db
          .from('rider_profiles')
          .select()
          .eq('id', id)
          .maybeSingle()
          .timeout(const Duration(seconds: 15));
      if (!mounted) return;
      if (row == null) {
        setState(() => error = 'This is not a rider account.');
        return;
      }
      // Show the details straight away; files and picture follow.
      setState(() => me = row);
      final list = await db.storage
          .from('rider-files')
          .list(path: id)
          .timeout(const Duration(seconds: 15));
      final path = row['avatar_path'] as String?;
      var url = newPhoto ? null : photo;
      if (isAvatar(path)) url = null;
      if (path != null && !isAvatar(path)) {
        url ??= await db.storage
            .from('rider-files')
            .createSignedUrl(path, 60 * 60 * 24 * 7)
            .timeout(const Duration(seconds: 15));
      }
      final names = list.map((f) => f.name).toSet();
      saved = _Saved(id, row, names, url);
      if (!mounted) return;
      setState(() {
        files = names;
        photo = url;
      });
    } catch (_) {
      if (!mounted) return;
      if (me == null) {
        setState(() => error = 'Could not load your profile. Check your internet.');
      } else {
        toast(context, 'Could not refresh your profile.');
      }
    }
  }

  Future<void> _signOut() async {
    await db.auth.signOut();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
        context, MaterialPageRoute<void>(builder: (_) => const Welcome()), (_) => false);
  }

  Future<void> _open(Widget page) async {
    await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));
    await _load();
  }

  Future<void> _changePhoto() async {
    final upload = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
              leading: const Icon(Icons.photo_library_rounded, color: purple),
              title: const Text('Upload photo'),
              onTap: () => Navigator.pop(sheet, true)),
          ListTile(
              leading: const Icon(Icons.face_rounded, color: purple),
              title: const Text('Choose avatar'),
              onTap: () => Navigator.pop(sheet, false)),
        ]),
      ),
    );
    if (upload == null || !mounted) return;
    if (upload) {
      if (!await pickAndUpload(context, 'photo')) return;
    } else {
      final chosen = await chooseAvatar(context, me?['avatar_path'] as String?);
      if (chosen == null) return;
      try {
        await db.from('rider_profiles').update({'avatar_path': chosen}).eq('id', uid);
      } catch (_) {
        if (mounted) toast(context, 'That did not work. Try again.');
        return;
      }
    }
    widget.onPhoto?.call();
    await _load(newPhoto: true);
  }

  Widget _header(Map<String, dynamic> row, String status) {
    final (label, color, background) = switch (status) {
      'verified' => ('Verified Rider', green, const Color(0xFFE9F9EF)),
      'pending' => ('Waiting for Approval', const Color(0xFF9A5B00), const Color(0xFFFFF1D6)),
      'rejected' => ('Not Approved', const Color(0xFFB4361A), const Color(0xFFFDE7E2)),
      _ => ('Account Not Verified', const Color(0xFF9A5B00), const Color(0xFFFFF1D6)),
    };
    return Column(children: [
      GestureDetector(
        onTap: _changePhoto,
        child: Stack(children: [
          Container(
            padding: const EdgeInsets.all(3),
            decoration: const BoxDecoration(color: purple, shape: BoxShape.circle),
            child: RiderPicture(
              name: '${row['name']}',
              image: riderImage(row['avatar_path'] as String?, photo),
              radius: 56,
            ),
          ),
          const Positioned(
            right: 0,
            bottom: 2,
            child: CircleAvatar(
                radius: 17,
                backgroundColor: purple,
                child: Icon(Icons.photo_camera_rounded, color: Colors.white, size: 18)),
          ),
        ]),
      ),
      const SizedBox(height: 10),
          Text('${row['name']}',
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: navy, fontSize: 24, fontWeight: FontWeight.w800)),
          const Text('Delivery Partner', style: TextStyle(color: navy)),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration:
                BoxDecoration(color: background, borderRadius: BorderRadius.circular(20)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(status == 'verified' ? Icons.verified_rounded : Icons.shield_rounded,
                  color: color, size: 16),
              const SizedBox(width: 6),
              Flexible(
                  child: Text(label,
                      style: TextStyle(
                          color: color, fontSize: 12, fontWeight: FontWeight.w700))),
            ]),
          ),
          if (status == 'unverified' || status == 'rejected') ...[
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () => _open(const VerifyPage()),
              style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(42), shape: const StadiumBorder()),
              child: const FittedBox(child: Text('Complete Verification  →')),
            ),
          ],
    ]);
  }

  Widget _details(Map<String, dynamic> row) {
    Widget line(IconData icon, String label, String value, VoidCallback onTap) => ListTile(
          leading: Icon(icon, color: navy),
          title: Text(label, style: const TextStyle(color: muted, fontSize: 12)),
          subtitle: Text(value, style: const TextStyle(color: navy, fontSize: 15)),
          trailing: const Icon(Icons.chevron_right_rounded, color: muted),
          onTap: onTap,
        );
    return Container(
      decoration: softCard(),
      child: Material(
        type: MaterialType.transparency,
        child: Column(children: [
          line(Icons.call_outlined, 'Phone', '${row['phone']}',
              () => _open(const SettingsPage())),
          line(Icons.mail_outline_rounded, 'Email', db.auth.currentUser?.email ?? '', () {}),
          if (row['kivo_id'] != null)
            line(Icons.badge_outlined, 'KIVO ID (tap to copy)', '${row['kivo_id']}', () async {
              await Clipboard.setData(ClipboardData(text: '${row['kivo_id']}'));
              if (mounted) toast(context, 'KIVO ID copied');
            }),
        ]),
      ),
    );
  }

  Widget _documents() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(2, 18, 0, 8),
          child: Text('My documents',
              style: TextStyle(color: navy, fontWeight: FontWeight.w800)),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final (file, label, icon) in riderDocuments)
              GestureDetector(
                onTap: () => _open(const VerifyPage()),
                child: Container(
                  width: 122,
                  margin: const EdgeInsets.only(right: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: softCard(),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(icon, color: navy),
                    const SizedBox(height: 16),
                    Text(label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: navy, fontSize: 12)),
                    Text(files.contains(file) ? 'Uploaded' : 'Missing',
                        style: const TextStyle(color: muted, fontSize: 11)),
                  ]),
                ),
              ),
          ]),
        ),
      ]);

  Widget _progress(Map<String, dynamic> row, String status) {
    bool filled(String key) => (row[key] as String? ?? '').trim().isNotEmpty;
    final steps = [
      ('Personal Info', filled('name') && filled('phone') && row['phone'] != 'Not given'),
      ('Vehicle Info', filled('vehicle_type') && filled('vehicle_plate')),
      ('Documents', status == 'verified' || hasAllDocuments(files)),
      ('Verification', status == 'verified'),
    ];
    final done = steps.where((s) => s.$2).length;
    final current = steps.indexWhere((s) => !s.$2);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: softCard(),
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: done / steps.length),
        duration: const Duration(milliseconds: 1000),
        curve: Curves.easeOutCubic,
        builder: (_, value, __) => Column(children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(done == steps.length ? 'Your profile is complete' : 'Complete your rider profile',
                    style: const TextStyle(color: navy, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(
                    done == steps.length
                        ? 'You are ready for delivery opportunities.'
                        : 'Finish the steps below to unlock more delivery opportunities.',
                    style: const TextStyle(color: muted, fontSize: 12)),
              ]),
            ),
            const SizedBox(width: 12),
            SizedBox.square(
              dimension: 64,
              child: Stack(fit: StackFit.expand, children: [
                CircularProgressIndicator(
                    value: value,
                    strokeWidth: 7,
                    color: green,
                    backgroundColor: lavender),
                Center(
                    child: Text('${(value * 100).round()}%',
                        style: const TextStyle(color: navy, fontWeight: FontWeight.w800))),
              ]),
            ),
          ]),
          const SizedBox(height: 12),
          LinearProgressIndicator(
              value: value,
              minHeight: 9,
              borderRadius: BorderRadius.circular(6),
              color: purple,
              backgroundColor: lavender),
          const SizedBox(height: 10),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            for (var i = 0; i < steps.length; i++)
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(
                          steps[i].$2
                              ? Icons.check_circle
                              : i == current
                                  ? Icons.circle
                                  : Icons.circle_outlined,
                          size: 18,
                          color: steps[i].$2 || i == current ? purple : muted),
                      const SizedBox(width: 3),
                      Text(steps[i].$1, style: const TextStyle(color: navy, fontSize: 11)),
                    ]),
                  ),
                ),
              ),
          ]),
        ]),
      ),
    );
  }

  Widget _group(
          String title, List<(IconData, String, String, VoidCallback, Color)> rows) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 18, 0, 8),
            child: Text(title,
                style: const TextStyle(color: navy, fontWeight: FontWeight.w800)),
          ),
          Container(
            decoration: softCard(),
            clipBehavior: Clip.antiAlias,
            child: Material(
              color: Colors.transparent,
              child: Column(children: [
                for (var i = 0; i < rows.length; i++) ...[
                  if (i > 0) const Divider(height: 1, color: lavender),
                  ListTile(
                    leading: Icon(rows[i].$1, color: navy),
                    title: Text(rows[i].$2,
                        style: const TextStyle(color: navy, fontWeight: FontWeight.w700)),
                    subtitle: Text(rows[i].$3,
                        style: const TextStyle(color: muted, fontSize: 12)),
                    trailing: const Icon(Icons.chevron_right_rounded, color: navy),
                    onTap: rows[i].$4,
                  ),
                ],
              ]),
            ),
          ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final row = me;
    final status = row?['verification_status'] as String? ?? 'unverified';
    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile', style: TextStyle(fontWeight: FontWeight.w800)),
        leading: widget.onTab == null
            ? null
            : IconButton(
                tooltip: 'Back to home',
                icon: const Icon(Icons.arrow_back_ios_new_rounded),
                onPressed: () => widget.onTab!(0)),
        actions: [
          IconButton(
              tooltip: 'Settings',
              icon: const Icon(Icons.settings_outlined, color: navy, size: 26),
              onPressed: () => _open(const SettingsPage())),
        ],
      ),
      body: row == null
          ? error == null
              ? const SkeletonPage()
              : Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(error!, textAlign: TextAlign.center),
                  TextButton(onPressed: () => _load(), child: const Text('Try again')),
                  TextButton(onPressed: _signOut, child: const Text('Log out')),
                ]))
          : RefreshIndicator(
              onRefresh: () => _load(),
              child: ListView(padding: const EdgeInsets.fromLTRB(18, 8, 18, 24), children: [
                Appear(child: _header(row, status)),
                if (status == 'rejected') ...[
                  const SizedBox(height: 10),
                  Text(
                      'Reason: ${row['verification_note'] ?? 'check your documents'}. '
                      'Upload again and resubmit.',
                      style: const TextStyle(color: Color(0xFFB4361A))),
                ],
                const SizedBox(height: 16),
                Appear(order: 1, child: _details(row)),
                _documents(),
                if (status != 'verified') ...[
                  const SizedBox(height: 16),
                  _progress(row, status),
                ],
                Appear(
                  order: 2,
                  child: _group('DELIVERY ACCOUNT', [
                    (Icons.inventory_2_rounded, 'My Deliveries', 'View your delivery history',
                        () => widget.onTab?.call(1),
                        purple),
                    (Icons.account_balance_wallet_rounded, 'Earnings History',
                        'Check your earnings', () => widget.onTab?.call(2), orange),
                  ]),
                ),
                Appear(
                  order: 3,
                  child: _group('RIDER INFORMATION', [
                    (Icons.two_wheeler_rounded, 'Vehicle Information', 'Add your vehicle details',
                        () => _open(const VehiclePage()), blue),
                    (Icons.description_rounded, 'Documents', 'Upload required documents',
                        () => _open(const VerifyPage()), orange),
                  ]),
                ),
                Appear(
                  order: 4,
                  child: _group('PREFERENCES & SUPPORT', [
                    (Icons.settings_rounded, 'Settings', 'Join a business with an invite code',
                        () => _open(const SettingsPage()), purple),
                    (Icons.headset_mic_rounded, 'Help & Support', 'Get help when you need it',
                        () => _open(const HelpPage()), green),
                  ]),
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: _signOut,
                  style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      side: const BorderSide(color: purple),
                      shape: const StadiumBorder()),
                  icon: const Icon(Icons.logout_rounded),
                  label: const Text('Log Out'),
                ),
              ]),
            ),
    );
  }
}
