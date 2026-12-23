import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'location.dart';
import 'main.dart';
import 'profile.dart';
import 'earnings.dart';
import 'trip.dart';

typedef Row_ = Map<String, dynamic>;

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int tab = 0;
  Row_? me;
  List<Row_> jobs = [];
  Duration online = Duration.zero;
  String? photo;
  bool loading = true;
  bool busy = false;
  String? error;
  Timer? timer;
  StreamSubscription<Position>? gps;
  DateTime? sentAt;
  bool starting = false;
  bool locationBlocked = false;

  @override
  void initState() {
    super.initState();
    load();
    timer = Timer.periodic(const Duration(seconds: 20), (_) => load());
  }

  @override
  void dispose() {
    timer?.cancel();
    gps?.cancel();
    super.dispose();
  }

  /// Sends the position while online or on a delivery, and stops otherwise.
  Future<void> share() async {
    final needed = me != null &&
        (me!['online'] == true ||
            jobs.any((j) =>
                const ['accepted', 'at_pickup', 'picked_up', 'at_customer']
                    .contains(j['rider_stage']) &&
                const ['pending', 'in_transit', 'delayed'].contains(j['status'])));
    if (!needed) {
      final old = gps;
      gps = null;
      sentAt = null;
      await old?.cancel();
      return;
    }
    if (gps != null || starting) return;
    starting = true;
    try {
      final allowed = await allowLocation();
      if (!mounted) return;
      setState(() => locationBlocked = !allowed);
      if (!allowed) return;
      gps = Geolocator.getPositionStream(locationSettings: riderLocationSettings)
          .listen(send, onError: (_) {
        gps?.cancel();
        gps = null;
      });
    } catch (_) {
      if (mounted) setState(() => locationBlocked = true);
    } finally {
      starting = false;
    }
  }

  Future<void> send(Position p) async {
    final now = DateTime.now();
    if (sentAt != null && now.difference(sentAt!).inSeconds < 8) return;
    sentAt = now;
    try {
      await db.rpc('update_my_location',
          params: {'p_lat': p.latitude, 'p_lng': p.longitude});
    } catch (_) {
      // Offline for a moment; the next position is sent again.
    }
  }

  DateTime get midnight {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  DateTime? time(Object? v) =>
      v == null ? null : DateTime.parse(v as String).toLocal();

  Future<void> load() async {
    try {
      final profile = await db
          .from('rider_profiles')
          .select()
          .eq('id', db.auth.currentUser!.id)
          .maybeSingle();
      var list = <Row_>[];
      var total = Duration.zero;
      if (profile != null) {
        final path = profile['avatar_path'] as String?;
        if (path != null && photo == null) {
          photo = await db.storage.from('rider-files').createSignedUrl(path, 3600);
        }
        list = List<Row_>.from(await db.rpc('rider_deliveries') as List);
        final sessions = await db.from('rider_sessions').select().or(
            'ended_at.is.null,ended_at.gte.${midnight.toUtc().toIso8601String()}');
        for (final s in sessions) {
          var start = time(s['started_at'])!;
          if (start.isBefore(midnight)) start = midnight;
          total += (time(s['ended_at']) ?? DateTime.now()).difference(start);
        }
      }
      if (!mounted) return;
      setState(() {
        me = profile;
        jobs = list;
        online = total;
        loading = false;
        error = null;
      });
      unawaited(share());
    } catch (_) {
      if (mounted) {
        setState(() {
          loading = false;
          error = 'Could not refresh. Pull down to try again.';
        });
      }
    }
  }

  Future<void> run(String function, Row_ params) async {
    setState(() => busy = true);
    try {
      await db.rpc(function, params: params);
    } on PostgrestException catch (e) {
      if (mounted) toast(context, e.message);
    } catch (_) {
      if (mounted) toast(context, 'That did not work. Try again.');
    }
    await load();
    if (mounted) setState(() => busy = false);
  }

  List<Row_> get requests => jobs
      .where((j) => j['rider_stage'] == null && j['status'] == 'pending')
      .toList();

  int earned(DateTime from, DateTime to) => jobs.where((j) {
        final at = time(j['delivered_at']);
        return j['rider_stage'] != null &&
            at != null &&
            !at.isBefore(from) &&
            at.isBefore(to);
      }).fold(0, (sum, j) => sum + (j['fee'] as int));

  Widget card(Widget child, {Color color = Colors.white}) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(16),
            boxShadow: const [
              BoxShadow(color: Color(0x14000000), blurRadius: 10)
            ]),
        child: child,
      );

  Widget stat(IconData icon, Color color, String value, String label) =>
      Expanded(
        child: card(Column(children: [
          Icon(icon, color: color),
          Text(value,
              style:
                  const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          Text(label, style: const TextStyle(fontSize: 12)),
        ])),
      );

  void open(Row_ j) => Navigator.push(context,
          MaterialPageRoute<void>(builder: (_) => Trip(id: j['id'] as String)))
      .then((_) => load());

  Widget job(Row_ j) {
    final isNew = j['rider_stage'] == null && j['status'] == 'pending';
    return GestureDetector(onTap: () => open(j), child: card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        const Icon(Icons.storefront, color: purple, size: 36),
        const SizedBox(width: 10),
        Expanded(
            child: Text('${j['business_name']}\n${j['code']}',
                style: const TextStyle(fontWeight: FontWeight.w700))),
        Chip(label: Text('₦${j['fee']}')),
      ]),
      Text('Pickup: ${j['pickup_address']}\nDrop-off: ${j['dropoff_address']}'),
      if (j['recipient_name'] != null)
        Text('Customer: ${j['recipient_name']} ${j['recipient_phone'] ?? ''}'),
      const SizedBox(height: 10),
      if (isNew)
        Row(children: [
          Expanded(
              child: OutlinedButton(
                  onPressed: busy
                      ? null
                      : () => run('decline_delivery', {'p_id': j['id']}),
                  child: const Text('Decline'))),
          const SizedBox(width: 12),
          Expanded(
              child: FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                  onPressed: busy
                      ? null
                      : () async {
                          await run('accept_delivery', {'p_id': j['id']});
                          if (mounted) open(j);
                        },
                  child: const Text('Accept'))),
        ])
      else
        Text('Status: ${j['rider_stage'] ?? j['status']}',
            style: const TextStyle(color: purple)),
    ])));
  }

  Widget page(List<Widget> children) => SafeArea(
        child: RefreshIndicator(
          onRefresh: load,
          child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(18),
              children: [
                if (error != null) Text(error!),
                ...children,
              ]),
        ),
      );

  Widget home() {
    final tomorrow = DateTime(midnight.year, midnight.month, midnight.day + 1);
    final yesterday = DateTime(midnight.year, midnight.month, midnight.day - 1);
    final today = earned(midnight, tomorrow);
    final before = earned(yesterday, midnight);
    final count = jobs.where((j) {
      final at = time(j['delivered_at']);
      return j['rider_stage'] == 'completed' &&
          at != null &&
          !at.isBefore(midnight);
    }).length;
    final isOnline = me?['online'] == true;
    return page([
      Row(children: [
        Image.asset('assets/images/logo.png', height: 34),
        const Text('IVO',
            style: TextStyle(
                color: navy, fontSize: 26, fontWeight: FontWeight.w800)),
        const Spacer(),
        IconButton(
            onPressed: () => toast(context, 'Notifications are not ready yet.'),
            icon: const Icon(Icons.notifications_none)),
        IconButton(
            onPressed: () => setState(() => tab = 3),
            icon: CircleAvatar(
                backgroundImage: photo == null
                    ? const AssetImage('assets/images/avatar.jpg')
                        as ImageProvider
                    : NetworkImage(photo!))),
      ]),
      Text('Hello, ${me?['name']} 👋',
          style: const TextStyle(
              color: navy, fontSize: 20, fontWeight: FontWeight.w800)),
      const SizedBox(height: 12),
      card(
          color: purple,
          Row(children: [
            Expanded(
              child: Text(
                  "Today's Earnings\n₦$today"
                  '${before > 0 ? '\n${((today - before) * 100 / before).round()}% vs yesterday' : ''}',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w800)),
            ),
            const Icon(Icons.bar_chart, color: Colors.white54, size: 64),
          ])),
      Row(children: [
        stat(Icons.inventory_2, purple, '$count', 'Deliveries'),
        const SizedBox(width: 8),
        stat(Icons.schedule, purple,
            '${(online.inMinutes / 60).toStringAsFixed(1)} hrs', 'Online'),
        const SizedBox(width: 8),
        stat(Icons.star, orange, 'New', 'Rating'),
      ]),
      card(SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(isOnline ? 'You are Online' : 'You are Offline'),
        activeTrackColor: Colors.green,
        value: isOnline,
        onChanged: busy ? null : (v) => run('set_online', {'p_online': v}),
      )),
      Row(children: [
        const Expanded(
            child: Text('New Requests',
                style: TextStyle(fontWeight: FontWeight.w800))),
        TextButton(
            onPressed: () => setState(() => tab = 1),
            child: const Text('See all →')),
      ]),
      if (locationBlocked)
        const Text(
            'Turn on location and allow KIVO Rider to use it, so businesses can see you.',
            style: TextStyle(color: Colors.red)),
      if (requests.isEmpty)
        Text(isOnline ? 'No requests yet.' : 'Go online to see open requests.'),
      ...requests.take(2).map(job),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (me == null) return const Profile();
    return Scaffold(
      body: switch (tab) {
        0 => home(),
        1 => page([
            const Text('Deliveries',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            if (jobs.isEmpty) const Text('No deliveries yet.'),
            ...jobs.map(job),
          ]),
        2 => Earnings(jobs: jobs),
        _ => Profile(onTab: (i) => setState(() => tab = i)),
      },
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      floatingActionButton: FloatingActionButton(
          backgroundColor: purple,
          foregroundColor: Colors.white,
          shape: const CircleBorder(),
          onPressed: () => setState(() => tab = 1),
          child: const Icon(Icons.near_me)),
      bottomNavigationBar: BottomAppBar(
        color: Colors.white,
        padding: EdgeInsets.zero,
        child: Row(children: [
          nav(0, Icons.home, 'Home'),
          nav(1, Icons.local_shipping_outlined, 'Deliveries'),
          const SizedBox(width: 72),
          nav(2, Icons.account_balance_wallet_outlined, 'Earnings'),
          nav(3, Icons.person_outline, 'Profile'),
        ]),
      ),
    );
  }

  Widget nav(int i, IconData icon, String label) => Expanded(
        child: InkWell(
          onTap: () {
            setState(() => tab = i);
            load();
          },
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, color: tab == i ? purple : Colors.grey),
            Text(label,
                style: TextStyle(
                    fontSize: 11, color: tab == i ? purple : Colors.grey)),
          ]),
        ),
      );
}
