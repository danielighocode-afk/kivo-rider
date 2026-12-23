import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'main.dart';

class Profile extends StatefulWidget {
  const Profile({super.key});
  @override
  State<Profile> createState() => _ProfileState();
}

class _ProfileState extends State<Profile> {
  Map<String, dynamic>? me;
  Set<String> files = {};
  String? photo;
  String? error;
  final vehicle = TextEditingController();
  final plate = TextEditingController();
  final code = TextEditingController();

  String get uid => db.auth.currentUser!.id;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final row =
          await db.from('rider_profiles').select().eq('id', uid).maybeSingle();
      if (row == null) {
        setState(() => error = 'This is not a rider account.');
        return;
      }
      final list = await db.storage.from('rider-files').list(path: uid);
      final path = row['avatar_path'] as String?;
      final url = path == null
          ? null
          : await db.storage.from('rider-files').createSignedUrl(path, 3600);
      if (!mounted) return;
      setState(() {
        me = row;
        error = null;
        files = list.map((f) => f.name).toSet();
        photo = url;
        vehicle.text = row['vehicle_type'] as String? ?? '';
        plate.text = row['vehicle_plate'] as String? ?? '';
      });
    } catch (_) {
      if (mounted) setState(() => error = 'Could not load your profile.');
    }
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    try {
      await action();
      if (mounted) toast(context, done);
      await _load();
    } on PostgrestException catch (e) {
      if (mounted) toast(context, e.message);
    } catch (_) {
      if (mounted) toast(context, 'That did not work. Try again.');
    }
  }

  Future<void> _upload(String file) async {
    final picked = await ImagePicker()
        .pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 80);
    if (picked == null) return;
    await _run(() async {
      final bytes = await picked.readAsBytes();
      await db.storage.from('rider-files').uploadBinary('$uid/$file', bytes,
          fileOptions: const FileOptions(upsert: true));
      if (file == 'photo') {
        await db
            .from('rider_profiles')
            .update({'avatar_path': '$uid/$file'}).eq('id', uid);
      }
    }, 'Uploaded');
  }

  Future<void> _signOut() async {
    await db.auth.signOut();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(context,
        MaterialPageRoute<void>(builder: (_) => const Welcome()), (_) => false);
  }

  Widget _document(String file, String label) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(files.contains(file) ? Icons.check_circle : Icons.upload,
            color: files.contains(file) ? Colors.green : orange),
        title: Text(label),
        subtitle: Text(files.contains(file) ? 'Uploaded' : 'Tap to upload'),
        onTap: () => _upload(file),
      );

  @override
  Widget build(BuildContext context) {
    final row = me;
    final status = row?['verification_status'] as String?;
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: row == null
          ? Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
              error == null ? const CircularProgressIndicator() : Text(error!),
              TextButton(onPressed: _load, child: const Text('Try again')),
              TextButton(onPressed: _signOut, child: const Text('Log out')),
            ]))
          : ListView(padding: const EdgeInsets.all(20), children: [
              Center(
                child: GestureDetector(
                  onTap: () => _upload('photo'),
                  child: CircleAvatar(
                    radius: 52,
                    backgroundImage:
                        photo == null ? null : NetworkImage(photo!),
                    child: photo == null
                        ? const Icon(Icons.add_a_photo, size: 32)
                        : null,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text('${row['name']}\n${row['phone']}\nStatus: $status',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: navy, fontWeight: FontWeight.w700)),
              const SizedBox(height: 16),
              TextField(
                  controller: vehicle,
                  decoration: const InputDecoration(
                      labelText: 'Vehicle (e.g. motorcycle)')),
              const SizedBox(height: 12),
              TextField(
                  controller: plate,
                  decoration:
                      const InputDecoration(labelText: 'Plate number')),
              TextButton(
                  onPressed: () => _run(
                      () => db.from('rider_profiles').update({
                            'vehicle_type': vehicle.text.trim(),
                            'vehicle_plate': plate.text.trim()
                          }).eq('id', uid),
                      'Saved'),
                  child: const Text('Save vehicle')),
              _document('government_id', 'Government ID'),
              _document('vehicle_papers', 'Vehicle papers'),
              if (status == 'unverified' || status == 'rejected')
                FilledButton(
                    onPressed: files.contains('government_id') &&
                            files.contains('vehicle_papers')
                        ? () => _run(
                            () => db.rpc('submit_for_verification'),
                            'Sent for approval')
                        : null,
                    child: const Text('Submit for approval')),
              const Divider(height: 40),
              const Text('Employed by a business? Enter their invite code.'),
              const SizedBox(height: 8),
              TextField(
                  controller: code,
                  decoration:
                      const InputDecoration(labelText: 'Invite code')),
              TextButton(
                  onPressed: () => _run(
                      () => db.rpc('join_business',
                          params: {'p_code': code.text.trim()}),
                      'You joined the business'),
                  child: const Text('Join business')),
              TextButton(onPressed: _signOut, child: const Text('Log out')),
            ]),
    );
  }
}
