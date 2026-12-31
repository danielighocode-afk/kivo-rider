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
import 'notifications.dart';
import 'offer.dart';
import 'profile.dart';
import 'verify.dart';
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
  List<Row_> invites = [];
  List<Row_> priceJobs = [];
  final prices = <String, ValueNotifier<int>>{};
  double average = 0;
  int ratings = 0;
  int unread = 0;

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
        // Extras: the rest of the screen still loads if these cannot.
        try {
          invites = List<Row_>.from(await db.rpc('my_invites') as List);
          priceJobs = List<Row_>.from(await db.rpc('price_jobs') as List);
          final r = (await db.rpc('rider_rating',
              params: {'p_user': db.auth.currentUser!.id}) as List).first as Map;
          average = (r['average'] as num?)?.toDouble() ?? 0;
          ratings = r['total'] as int;
        } catch (_) {}
        try {
          unread =
              (await db.from('notifications').select('id').eq('read', false).limit(100)).length;
        } catch (_) {}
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
            events.add(Activity(at, 'Delivered ${j['code']}', j));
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
      for (final j in priceJobs) {
        final path = j['business_photo'] as String?;
        if (path == null) continue;
        signed[path] ??= await db.storage
            .from('business-files')
            .createSignedUrl(path, 604800);
        found[j['delivery_id'] as String] = signed[path]!;
      }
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

  Widget job(Row_ j) {
    final state = stateOf(j);
    final isNew = j['rider_stage'] == null && j['status'] == 'pending';
    Widget line(IconData icon, Color color, String text) => Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(children: [
            Icon(icon, color: color, size: 16),
            const SizedBox(width: 8),
            Expanded(
                child: Text(text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: navy, fontSize: 13))),
          ]),
        );
    return GestureDetector(
        onTap: () => open(j),
        child: card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Text('${j['code']}  ·  ${MaterialLocalizations.of(context).formatShortMonthDay(dateOf(j))}',
                  style: const TextStyle(color: muted, fontSize: 12)),
            ),
            UnreadBadge(j['id'] as String),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                  color: state.color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20)),
              child: Text(state.label,
                  style: TextStyle(
                      color: state.color, fontSize: 11, fontWeight: FontWeight.w700)),
            ),
          ]),
          const SizedBox(height: 6),
          Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Container(
                width: 36,
                height: 36,
                color: lavender,
                child: photos[j['id']] == null
                    ? const Icon(Icons.storefront_rounded, color: purple, size: 22)
                    : Image.network(photos[j['id']]!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) =>
                            const Icon(Icons.storefront_rounded, color: purple, size: 22)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text('${j['business_name']}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: navy, fontSize: 15, fontWeight: FontWeight.w800)),
            ),
            Text(naira(j['fee'] as int),
                style: const TextStyle(
                    color: purple, fontSize: 15, fontWeight: FontWeight.w800)),
          ]),
          line(Icons.circle, purple, '${j['pickup_address']}'),
          line(Icons.location_on, orange, '${j['dropoff_address']}'),
          if (j['recipient_name'] != null)
            line(Icons.person_outline_rounded, muted,
                [j['recipient_name'], j['recipient_phone']].whereType<String>().join('  ·  ')),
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

  /// A business's price: take it, ask for another, or pass.
  Widget offerCard(Row_ j) {
    final id = j['delivery_id'] as String;
    final asked = j['price'] as int;
    final price = prices.putIfAbsent('$id:$asked', () => ValueNotifier(asked));
    Future<void> send(int? amount) =>
        run('offer_price', {'p_delivery': id, 'p_price': amount});

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: softCard(),
      child: OfferBox(
        job: j,
        photo: photos[id],
        price: price,
        busy: busy,
        send: send,
        onDetails: () async {
          await Navigator.push<void>(
              context,
              MaterialPageRoute<void>(
                  builder: (_) =>
                      OfferDetails(job: j, photo: photos[id], price: price, send: send)));
          if (mounted) load();
        },
      ),
    );
  }

  Widget inviteCard(Row_ i) {
    Future<void> answer(bool accept) async {
      await run('answer_invite', {'p_business': i['business_id'], 'p_accept': accept});
      if (mounted) load();
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: softCard(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('${i['name']} wants to add you as their rider',
            style: const TextStyle(color: navy, fontWeight: FontWeight.w800)),
        const Text('They will see your phone number if you accept.',
            style: TextStyle(color: muted, fontSize: 12)),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
              child: OutlinedButton(
                  onPressed: busy ? null : () => answer(false), child: const Text('Decline'))),
          const SizedBox(width: 10),
          Expanded(
              child: FilledButton(
                  onPressed: busy ? null : () => answer(true), child: const Text('Accept'))),
        ]),
      ]),
    );
  }

  Widget verifyCard(String status) => Container(
        decoration: softCard(),
        child: Material(
          type: MaterialType.transparency,
          child: ListTile(
            leading: const Icon(Icons.verified_user_outlined, color: navy, size: 28),
            title: Text(
                switch (status) {
                  'pending' => 'Documents under review',
                  'rejected' => 'Documents not approved',
                  _ => 'Get verified',
                },
                style: const TextStyle(color: navy, fontWeight: FontWeight.w800)),
            subtitle: Text(switch (status) {
              'pending' => 'We will update you here.',
              'rejected' => 'Tap to see why and upload again.',
              _ => 'Upload your documents to get independent requests.',
            }),
            trailing: const Icon(Icons.chevron_right_rounded, color: navy),
            onTap: () async {
              await Navigator.push<void>(
                  context, MaterialPageRoute<void>(builder: (_) => const VerifyPage()));
              if (mounted) load();
            },
          ),
        ),
      );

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
        alert: unread > 0,
        onBell: () async {
          await Navigator.push<void>(context,
              MaterialPageRoute<void>(builder: (_) => const NotificationsScreen()));
          if (mounted) load();
        },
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
        StatTile(
            icon: Icons.star_rounded,
            color: const Color(0xFFF59E0B),
            value: ratings == 0 ? 'Not Rated' : average.toStringAsFixed(1),
            label: ratings == 0 ? 'Yet' : '$ratings ${ratings == 1 ? 'rating' : 'ratings'}'),
      ]),
      for (final j in priceJobs) ...[const SizedBox(height: 14), offerCard(j)],
      for (final i in invites) ...[const SizedBox(height: 14), inviteCard(i)],
      // Unverified riders only get requests from businesses that hired them.
      if (me != null && me!['verification_status'] != 'verified') ...[
        const SizedBox(height: 14),
        verifyCard('${me!['verification_status']}'),
      ],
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
