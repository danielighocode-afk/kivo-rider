import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'avatars.dart';
import 'chat.dart';
import 'dashboard.dart';
import 'deliveries.dart';
import 'job.dart';
import 'location.dart';
import 'main.dart';
import 'motion.dart';
import 'profile.dart';
import 'skeleton.dart';
import 'earnings.dart';
import 'trip.dart';

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  Map<String, String> photos = {};
  final signed = <String, String>{};
  int tab = 0;
  Row_? me;
  List<Row_> jobs = [];
  Duration online = Duration.zero;
  List<Activity> activity = [];
  bool hideMoney = false;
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
    goHome.addListener(showHome);
    load();
    timer = Timer.periodic(const Duration(seconds: 10), (_) => load());
  }

  @override
  void dispose() {
    goHome.removeListener(showHome);
    timer?.cancel();
    gps?.cancel();
    super.dispose();
  }

  void showHome() {
    setState(() => tab = 0);
    load();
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
      final events = <Activity>[];
      if (profile != null) {
        final path = profile['avatar_path'] as String?;
        if (path != null && !isAvatar(path) && photo == null) {
          photo = await db.storage.from('rider-files').createSignedUrl(path, 60 * 60 * 24 * 7);
        }
        list = List<Row_>.from(await db.rpc('rider_deliveries') as List);
        final sessions = await db.from('rider_sessions').select().or(
            'ended_at.is.null,ended_at.gte.${midnight.toUtc().toIso8601String()}');
        for (final s in sessions) {
          final began = time(s['started_at'])!, ended = time(s['ended_at']);
          if (!began.isBefore(midnight)) events.add(Activity(began, 'You went online'));
          if (ended != null && !ended.isBefore(midnight)) {
            events.add(Activity(ended, 'You went offline'));
          }
          var start = time(s['started_at'])!;
          if (start.isBefore(midnight)) start = midnight;
          total += (time(s['ended_at']) ?? DateTime.now()).difference(start);
        }
        for (final j in list) {
          final at = time(j['delivered_at']);
          if (j['rider_stage'] == 'completed' && at != null && !at.isBefore(midnight)) {
            events.add(Activity(at, 'Delivered ${j['code']}'));
          }
        }
        events.sort((a, b) => b.at.compareTo(a.at));
      }
      if (!mounted) return;
      setState(() {
        me = profile;
        jobs = list;
        online = total;
        activity = events;
        loading = false;
        error = null;
      });
      unawaited(share());
      unawaited(loadPhotos());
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

  /// Each delivery's business picture. Cards keep the shop icon without one.
  Future<void> loadPhotos() async {
    try {
      final found = <String, String>{};
      for (final row in await db.rpc('delivery_business_photos') as List) {
        final path = row['avatar_path'] as String;
        signed[path] ??= await db.storage
            .from('business-files')
            .createSignedUrl(path, 604800);
        found[row['delivery_id'] as String] = signed[path]!;
      }
      if (mounted) setState(() => photos = found);
    } catch (_) {
      // The database script has not been run yet, or there is no connection.
    }
  }

  Widget card(Widget child) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: softCard(),
        child: child,
      );

  /// A finished delivery shows its receipt; anything else shows the map.
  void open(Row_ j) => (stateOf(j) == JobState.completed
          ? openReceipt(context, j)
          : Navigator.push(context,
              MaterialPageRoute<void>(builder: (_) => Trip(id: j['id'] as String))))
      .then((_) => load());

  Widget stop(IconData icon, Color color, double size, String text) => Row(children: [
        SizedBox(width: 24, child: Icon(icon, color: color, size: size)),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: const TextStyle(color: navy, fontSize: 14))),
      ]);

  Widget job(Row_ j) {
    final state = stateOf(j);
    final isNew = j['rider_stage'] == null && j['status'] == 'pending';
    final picture = photos[j['id']];
    const shop = Icon(Icons.storefront_rounded, color: purple, size: 28);
    return GestureDetector(
        onTap: () => open(j),
        child: card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Container(
                width: 48,
                height: 48,
                color: lavender,
                child: picture == null
                    ? shop
                    : Image.network(picture, fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => shop),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${j['business_name']}',
                    style: const TextStyle(
                        color: navy, fontSize: 16, fontWeight: FontWeight.w800)),
                Text('${j['code']}', style: const TextStyle(color: muted)),
                Text(MaterialLocalizations.of(context).formatMediumDate(dateOf(j)),
                    style: const TextStyle(color: muted, fontSize: 12)),
              ]),
            ),
            UnreadBadge(j['id'] as String),
            const SizedBox(width: 6),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                    color: background, borderRadius: BorderRadius.circular(12)),
                child: Text(naira(j['fee'] as int),
                    style: const TextStyle(
                        color: navy, fontSize: 16, fontWeight: FontWeight.w800)),
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                    color: state.color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20)),
                child: Text(state.label,
                    style: TextStyle(
                        color: state.color, fontSize: 12, fontWeight: FontWeight.w700)),
              ),
            ]),
          ]),
          const SizedBox(height: 12),
          stop(Icons.circle, purple, 12, 'Pickup: ${j['pickup_address']}'),
          // The dotted line from the purple dot down to the orange pin.
          SizedBox(
            width: 24,
            child: Column(children: [
              for (var i = 0; i < 3; i++)
                Container(
                    width: 2,
                    height: 3,
                    margin: const EdgeInsets.symmetric(vertical: 1),
                    color: Colors.black26),
            ]),
          ),
          stop(Icons.location_on, orange, 22, 'Drop-off: ${j['dropoff_address']}'),
          if (j['recipient_name'] != null) ...[
            const SizedBox(height: 10),
            stop(Icons.people_alt_outlined, muted, 20, 'Customer: ${j['recipient_name']}'),
            if (j['recipient_phone'] != null)
              Padding(
                  padding: const EdgeInsets.only(left: 32),
                  child: Text('${j['recipient_phone']}',
                      style: const TextStyle(color: muted))),
          ],
          if (isNew) ...[
            const SizedBox(height: 10),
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
            ]),
          ],
        ])));
  }

  Widget page(List<Widget> children) => SafeArea(
        child: RefreshIndicator(
          onRefresh: load,
          child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 40),
              children: [
                if (error != null) Text(error!),
                for (var i = 0; i < children.length; i++) Appear(order: i, child: children[i]),
              ]),
        ),
      );

  void showActivity() => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (_) => SafeArea(
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(18), children: [
            const Text("Today's Activity",
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            if (activity.isEmpty) const Text('Nothing yet today.'),
            for (final a in activity) ActivityRow(a),
          ]),
        ),
      );

  String get onlineTime => online.inMinutes < 60
      ? '${online.inMinutes} mins'
      : '${(online.inMinutes / 60).toStringAsFixed(1)} hrs';

  Widget home() {
    final tomorrow = DateTime(midnight.year, midnight.month, midnight.day + 1);
    final yesterday = DateTime(midnight.year, midnight.month, midnight.day - 1);
    final count = jobs.where((j) {
      final at = time(j['delivered_at']);
      return j['rider_stage'] == 'completed' && at != null && !at.isBefore(midnight);
    }).length;
    final isOnline = me?['online'] == true;
    return page([
      HomeHeader(
        name: '${me?['name']}'.split(' ').first,
        photo: riderImage(me?['avatar_path'] as String?, photo),
        alert: requests.isNotEmpty,
        onBell: () => requests.isEmpty
            ? toast(context, 'No new requests.')
            : setState(() => tab = 1),
        onProfile: () => setState(() => tab = 3),
      ),
      const SizedBox(height: 14),
      EarningsCard(
        today: earned(midnight, tomorrow),
        yesterday: earned(yesterday, midnight),
        hidden: hideMoney,
        onHide: () => setState(() => hideMoney = !hideMoney),
        onDetails: () => setState(() => tab = 2),
      ),
      const SizedBox(height: 12),
      Row(children: [
        StatTile(
            icon: Icons.inventory_2_rounded,
            color: orange,
            value: '$count',
            label: 'Completed\nDeliveries'),
        const SizedBox(width: 10),
        StatTile(
            icon: Icons.schedule_rounded, color: blue, value: onlineTime, label: 'Online'),
        const SizedBox(width: 10),
        const StatTile(
            icon: Icons.star_rounded, color: Color(0xFFF59E0B), value: 'Not Rated', label: 'Yet'),
      ]),
      const SizedBox(height: 14),
      OnlineCard(
          online: isOnline,
          onChanged: busy ? null : (v) => run('set_online', {'p_online': v})),
      if (locationBlocked)
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text(
              'Turn on location and allow KIVO Rider to use it, so businesses can see you.',
              style: TextStyle(color: Colors.red)),
        ),
      const SizedBox(height: 8),
      Row(children: [
        const Expanded(
            child: Text('New Requests',
                style: TextStyle(color: navy, fontSize: 18, fontWeight: FontWeight.w800))),
        TextButton(
            onPressed: () => setState(() => tab = 1), child: const Text('See All →')),
      ]),
      if (requests.isEmpty)
        WaitingForRequests(online: isOnline)
      else
        Column(children: requests.take(2).map(job).toList()),
      const SizedBox(height: 16),
      ActivityCard(items: activity, onSeeAll: showActivity),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Scaffold(body: SkeletonPage());
    }
    if (me == null && error != null) {
      return Scaffold(
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Could not load. Check your internet.'),
            TextButton(onPressed: load, child: const Text('Try again')),
          ]),
        ),
      );
    }
    if (me == null) return const Profile();
    return Scaffold(
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 320),
        switchInCurve: Curves.easeOutCubic,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(begin: const Offset(0, 0.03), end: Offset.zero)
                .animate(animation),
            child: child,
          ),
        ),
        child: KeyedSubtree(
          key: ValueKey(tab),
          child: switch (tab) {
        0 => home(),
        1 => DeliveriesTab(jobs: jobs, card: job, onRefresh: load, error: error),
        2 => Earnings(jobs: jobs),
        _ => Profile(
            onTab: (i) => setState(() => tab = i),
            onPhoto: () {
              photo = null;
              load();
            }),
          },
        ),
      ),
      bottomNavigationBar: BottomAppBar(
        color: Colors.white,
        padding: EdgeInsets.zero,
        child: Row(children: [
          nav(0, Icons.home, 'Home'),
          nav(1, Icons.local_shipping_outlined, 'Deliveries'),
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
