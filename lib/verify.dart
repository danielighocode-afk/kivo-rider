import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'dashboard.dart';
import 'main.dart';
import 'profile.dart';
import 'profile_pages.dart';

/// Rider verification in three steps: photo, licence and ID, then vehicle.
class VerifyPage extends StatefulWidget {
  const VerifyPage({super.key});
  @override
  State<VerifyPage> createState() => _VerifyPageState();
}

class _VerifyPageState extends State<VerifyPage> {
  int step = 0;
  bool busy = false;
  String status = 'unverified';
  Map<String, String> links = {};

  bool get locked => status == 'pending' || status == 'verified';
  bool get complete => riderDocuments.every((d) => links.containsKey(d.$1));

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final row = await db.from('rider_profiles').select().eq('id', uid).single();
      final bucket = db.storage.from('rider-files');
      final found = <String, String>{};
      for (final f in await bucket.list(path: uid)) {
        found[f.name] = await bucket.createSignedUrl('$uid/${f.name}', 3600);
      }
      if (!mounted) return;
      setState(() {
        status = row['verification_status'] as String;
        links = found;
      });
    } catch (_) {
      if (mounted) toast(context, 'Could not load your files. Check your internet.');
    }
  }

  Future<void> _upload(String file, [ImageSource source = ImageSource.gallery]) async {
    setState(() => busy = true);
    if (await pickAndUpload(context, file, source)) await _load();
    if (mounted) setState(() => busy = false);
  }

  Widget _square(String file, String label) {
    final url = links[file];
    final fixed = locked && file != 'photo';
    return SizedBox(
      width: 130,
      child: Column(children: [
        InkWell(
          onTap: busy || fixed ? null : () => _upload(file),
          borderRadius: BorderRadius.circular(18),
          child: Container(
            width: 130,
            height: 118,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: lavender, borderRadius: BorderRadius.circular(18)),
            child: url == null
                ? const Icon(Icons.add_rounded, color: navy, size: 34)
                : Image.network(url,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) =>
                        const Icon(Icons.check_circle, color: green, size: 34)),
          ),
        ),
        const SizedBox(height: 8),
        Text(label, textAlign: TextAlign.center, style: const TextStyle(color: navy)),
      ]),
    );
  }

  List<Widget> _photoStep() => [
        for (final tip in const [
          'Face the camera with your whole face showing.',
          'No sunglasses, cap or helmet.',
          'Only you, against a plain background in good light.',
        ])
          ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: const Icon(Icons.check_rounded, color: navy),
              title: Text(tip, style: const TextStyle(color: navy, fontSize: 14))),
        const SizedBox(height: 12),
        Center(child: _square('photo', 'Profile photo')),
        const SizedBox(height: 12),
        OutlinedButton.icon(
            onPressed: busy ? null : () => _upload('photo', ImageSource.camera),
            icon: const Icon(Icons.photo_camera_outlined, color: navy),
            label: const Text('Open camera')),
      ];

  @override
  Widget build(BuildContext context) {
    const titles = ['Profile photo', 'Licence and ID', 'Vehicle'];
    return Scaffold(
      appBar: AppBar(),
      body: ListView(padding: const EdgeInsets.fromLTRB(22, 0, 22, 24), children: [
        Text(titles[step],
            style: const TextStyle(color: navy, fontSize: 28, fontWeight: FontWeight.w800)),
        const SizedBox(height: 18),
        if (step == 0) ..._photoStep(),
        if (step == 1)
          Wrap(spacing: 14, runSpacing: 14, children: [
            _square('rider_licence', "Rider's licence"),
            _square('government_id', 'Government ID'),
          ]),
        if (step == 2) ...[
          Wrap(spacing: 14, runSpacing: 14, children: [
            _square('vehicle_papers', 'Vehicle papers'),
            _square('rider_permit', "Edo rider's permit"),
          ]),
          const SizedBox(height: 16),
          OutlinedButton(
              onPressed: () => Navigator.push<void>(
                  context, MaterialPageRoute<void>(builder: (_) => const VehiclePage())),
              child: const Text('Add vehicle type and plate number')),
        ],
        if (busy) const Padding(padding: EdgeInsets.only(top: 16), child: LinearProgressIndicator()),
        if (locked)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text(
                status == 'verified' ? 'You are verified.' : 'Your documents are being reviewed.',
                style: const TextStyle(color: muted)),
          ),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 8, 22, 14),
          child: Row(children: [
            Expanded(
              child: Column(mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${step + 1} of 3',
                    style: const TextStyle(color: navy, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                LinearProgressIndicator(
                    value: (step + 1) / 3, color: purple, backgroundColor: lavender),
              ]),
            ),
            const SizedBox(width: 14),
            IconButton.filledTonal(
                tooltip: 'Previous step',
                onPressed: step == 0 ? null : () => setState(() => step--),
                icon: const Icon(Icons.chevron_left_rounded)),
            const SizedBox(width: 8),
            SizedBox(
              width: 112,
              child: FilledButton(
                onPressed: step < 2
                    ? () => setState(() => step++)
                    : locked || !complete
                        ? null
                        : () async {
                            await save(context, () => db.rpc('submit_for_verification'),
                                'Sent for approval');
                            await _load();
                          },
                child: Text(step < 2 ? 'Next' : 'Submit'),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
