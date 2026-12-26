import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dashboard.dart';
import 'main.dart';
import 'motion.dart';
import 'profile.dart';
import 'skeleton.dart';

/// Runs a database change and reports the result.
Future<bool> save(BuildContext context, Future<void> Function() action, String done) async {
  try {
    await action();
    if (context.mounted) toast(context, done);
    return true;
  } on PostgrestException catch (e) {
    if (context.mounted) toast(context, e.message);
  } catch (_) {
    if (context.mounted) toast(context, 'That did not work. Try again.');
  }
  return false;
}

Widget _page(String title, List<Widget> children) => Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        for (var i = 0; i < children.length; i++) Appear(order: i, child: children[i]),
      ]),
    );

class VehiclePage extends StatefulWidget {
  const VehiclePage({super.key});
  @override
  State<VehiclePage> createState() => _VehiclePageState();
}

class _VehiclePageState extends State<VehiclePage> {
  final vehicle = TextEditingController();
  final plate = TextEditingController();
  bool loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final row = await db.from('rider_profiles').select().eq('id', uid).single();
      vehicle.text = row['vehicle_type'] as String? ?? '';
      plate.text = row['vehicle_plate'] as String? ?? '';
      if (mounted) setState(() => loaded = true);
    } catch (_) {
      if (mounted) toast(context, 'Could not load your vehicle. Go back and try again.');
    }
  }

  @override
  void dispose() {
    vehicle.dispose();
    plate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _page('Vehicle Information', [
        if (!loaded) const Skeleton(height: 6),
        TextField(
            controller: vehicle,
            decoration: const InputDecoration(labelText: 'Vehicle (e.g. motorcycle)')),
        const SizedBox(height: 12),
        TextField(
            controller: plate, decoration: const InputDecoration(labelText: 'Plate number')),
        const SizedBox(height: 20),
        FilledButton(
            // Disabled until loaded, so empty boxes never overwrite saved details.
            onPressed: !loaded
                ? null
                : () async {
                    final ok = await save(
                        context,
                        () => db.from('rider_profiles').update({
                              'vehicle_type': vehicle.text.trim(),
                              'vehicle_plate': plate.text.trim()
                            }).eq('id', uid),
                        'Saved');
                    if (ok && context.mounted) Navigator.pop(context);
                  },
            child: const Text('Save vehicle')),
      ]);
}

/// What a rider uploads before they can be verified.
const riderDocuments = [
  ('government_id', 'Government ID', Icons.badge_outlined),
  ('rider_licence', "Rider's licence", Icons.credit_card_outlined),
  ('rider_permit', "Edo rider's permit", Icons.assignment_outlined),
  ('vehicle_papers', 'Vehicle papers', Icons.two_wheeler_rounded),
];

bool hasAllDocuments(Set<String> files) => riderDocuments.every((d) => files.contains(d.$1));

class DocumentsPage extends StatefulWidget {
  const DocumentsPage({super.key});
  @override
  State<DocumentsPage> createState() => _DocumentsPageState();
}

class _DocumentsPageState extends State<DocumentsPage> {
  Set<String> files = {};
  String status = 'unverified';
  String? note;
  bool loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final row = await db.from('rider_profiles').select().eq('id', uid).single();
      final list = await db.storage.from('rider-files').list(path: uid);
      if (!mounted) return;
      setState(() {
        status = row['verification_status'] as String;
        note = row['verification_note'] as String?;
        files = list.map((f) => f.name).toSet();
        loaded = true;
      });
    } catch (_) {
      if (mounted) toast(context, 'Could not load your documents. Go back and try again.');
    }
  }

  /// Documents cannot change while waiting for approval or once approved.
  bool get locked => !loaded || status == 'pending' || status == 'verified';

  Widget _summary() {
    final done = riderDocuments.where((d) => files.contains(d.$1)).length;
    final verified = status == 'verified';
    final share = verified ? 1.0 : done / riderDocuments.length;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: softCard(),
      child: Row(children: [
        SizedBox.square(
          dimension: 64,
          child: Stack(fit: StackFit.expand, children: [
            CircularProgressIndicator(
                value: share, strokeWidth: 7, color: purple, backgroundColor: lavender),
            Center(
                child: Text(verified ? '✓' : '$done/${riderDocuments.length}',
                    style: const TextStyle(color: navy, fontWeight: FontWeight.w800))),
          ]),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
                switch (status) {
                  'verified' => 'You are verified',
                  'pending' => 'Waiting for approval',
                  'rejected' => 'Not approved yet',
                  _ => 'Get verified',
                },
                style: const TextStyle(color: navy, fontSize: 16, fontWeight: FontWeight.w800)),
            Text(
                switch (status) {
                  'verified' => 'You can take independent requests.',
                  'pending' => 'We are checking your documents.',
                  'rejected' => note ?? 'Upload clear photos again, then resubmit.',
                  _ => 'Upload all four documents, then submit.',
                },
                style: const TextStyle(color: muted, fontSize: 12)),
          ]),
        ),
      ]),
    );
  }

  Widget _document(String file, String label, IconData icon) {
    final done = files.contains(file);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: softCard(),
      child: Material(
        type: MaterialType.transparency,
        child: ListTile(
          leading: Icon(icon, color: navy, size: 28),
          title: Text(label,
              style: const TextStyle(color: navy, fontWeight: FontWeight.w800)),
          subtitle: Text(done
              ? 'Uploaded'
              : locked
                  ? 'Not uploaded'
                  : 'Tap to upload a clear photo'),
          trailing: done
              ? const Icon(Icons.check_circle, color: green)
              : locked
                  ? null
                  : const Icon(Icons.upload_rounded, color: navy),
          onTap: locked
              ? null
              : () async {
                  if (await pickAndUpload(context, file)) await _load();
                },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => _page('Documents', [
        if (!loaded) const Skeleton(height: 6),
        _summary(),
        for (final (file, label, icon) in riderDocuments) _document(file, label, icon),
        if (status == 'unverified' || status == 'rejected')
          FilledButton(
              onPressed: loaded && hasAllDocuments(files)
                  ? () async {
                      await save(context, () => db.rpc('submit_for_verification'),
                          'Sent for approval');
                      await _load();
                    }
                  : null,
              child: const Text('Submit for approval')),
      ]);
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final code = TextEditingController();

  @override
  void dispose() {
    code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _page('Settings', [
        const Text('Work for a business? Enter the invite code they sent you.'),
        const SizedBox(height: 12),
        TextField(
            controller: code,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(labelText: 'Invite code')),
        const SizedBox(height: 16),
        FilledButton(
            onPressed: () => save(
                context,
                () => db.rpc('join_business', params: {'p_code': code.text.trim()}),
                'You joined the business'),
            child: const Text('Join business')),
      ]);
}

class HelpPage extends StatelessWidget {
  const HelpPage({super.key});

  @override
  Widget build(BuildContext context) => _page('Help & Support', [
        const ListTile(
            leading: Icon(Icons.call_rounded, color: purple),
            title: Text('Problem with a delivery?'),
            subtitle: Text('Call the business from the delivery screen.')),
        const ListTile(
            leading: Icon(Icons.verified_user_rounded, color: purple),
            title: Text('Getting verified'),
            subtitle: Text('Profile > Documents: upload all four, then submit for approval.')),
        const ListTile(
            leading: Icon(Icons.location_on_rounded, color: purple),
            title: Text('Businesses cannot see you?'),
            subtitle: Text('Go online, turn on phone location and allow KIVO Rider to use it.')),
        const ListTile(
            leading: Icon(Icons.lock_rounded, color: purple),
            title: Text('Delivery code'),
            subtitle: Text('Ask the customer for it. After 5 wrong tries, call the business.')),
      ]);
}
