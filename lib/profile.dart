import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'main.dart';

class Profile extends StatefulWidget {
  const Profile({super.key, this.onTab});
  final void Function(int)? onTab;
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
                    radius: 56,
                    backgroundImage: photo == null
                        ? const AssetImage('assets/images/avatar.jpg')
                            as ImageProvider
                        : NetworkImage(photo!),
                  ),
                ),
              ),
              const Text('Tap the picture to change it',
                  textAlign: TextAlign.center, style: TextStyle(fontSize: 11)),
              Text('${row['name']}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: navy, fontSize: 22, fontWeight: FontWeight.w800)),
              Center(
                  child: Chip(
                      avatar: Icon(
                          status == 'verified'
                              ? Icons.verified
                              : Icons.hourglass_empty,
                          color: status == 'verified' ? Colors.green : orange),
                      label: Text(status == 'verified'
                          ? 'Verified Rider'
                          : 'Status: $status'))),
              ListTile(
                  leading: const Icon(Icons.local_shipping, color: purple),
                  title: const Text('My Deliveries'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => widget.onTab?.call(1)),
              ListTile(
                  leading: const Icon(Icons.account_balance_wallet, color: purple),
                  title: const Text('Earnings History'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => widget.onTab?.call(2)),
              ExpansionTile(
                  leading: const Icon(Icons.two_wheeler, color: purple),
                  title: const Text('Vehicle Information'),
                  childrenPadding: const EdgeInsets.all(8),
                  children: [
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
]),
              ExpansionTile(
                  leading: const Icon(Icons.description, color: purple),
                  title: const Text('Documents'),
                  childrenPadding: const EdgeInsets.all(8),
                  children: [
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
]),
              ExpansionTile(
                  leading: const Icon(Icons.settings, color: purple),
                  title: const Text('Settings'),
                  childrenPadding: const EdgeInsets.all(8),
                  children: [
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
]),
              ExpansionTile(
                  leading: const Icon(Icons.help_outline, color: purple),
                  title: const Text('Help & Support'),
                  childrenPadding: const EdgeInsets.all(8),
                  children: [const Text('For a delivery problem, call the business from the delivery screen.')]),
              OutlinedButton.icon(
                  onPressed: _signOut,
                  icon: const Icon(Icons.logout),
                  label: const Text('Log Out')),
            ]),
    );
  }
}
