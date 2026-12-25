import 'package:flutter/material.dart';
import 'avatars.dart';
import 'job.dart';
import 'main.dart';
import 'motion.dart';

const green = Color(0xFF16A34A);
const muted = Color(0xFF6B6880);
const lavender = Color(0xFFF1EAFB);

BoxDecoration softCard({Color color = Colors.white, double radius = 20}) => BoxDecoration(
    color: color,
    borderRadius: BorderRadius.circular(radius),
    boxShadow: const [
      BoxShadow(color: Color(0x148C5CCC), blurRadius: 16, offset: Offset(0, 6))
    ]);

/// One line in "Your Activity".
class Activity {
  Activity(this.at, this.text, [this.job]);

  /// The delivery behind this line, if any. Tapping it opens the receipt.
  final Row_? job;

  final DateTime at;
  final String text;

  String get time {
    final hour = at.hour % 12 == 0 ? 12 : at.hour % 12;
    return '$hour:${at.minute.toString().padLeft(2, '0')} ${at.hour < 12 ? 'AM' : 'PM'}';
  }
}

class HomeHeader extends StatelessWidget {
  const HomeHeader(
      {super.key,
      required this.name,
      required this.photo,
      required this.alert,
      required this.onBell,
      required this.onProfile});

  final String name;
  final ImageProvider? photo;
  final bool alert;
  final VoidCallback onBell;
  final VoidCallback onProfile;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            GestureDetector(
              onTap: onProfile,
              child: RiderPicture(name: name, image: photo, radius: 28),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Hello, $name 👋',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: navy, fontSize: 21, fontWeight: FontWeight.w800)),
                const Text('Ready to deliver?',
                    style: TextStyle(color: muted, fontSize: 14)),
              ]),
            ),
            IconButton(
              tooltip: 'Notifications',
              onPressed: onBell,
              icon: Badge(
                  isLabelVisible: alert,
                  smallSize: 9,
                  child: const Icon(Icons.notifications_none_rounded, color: navy, size: 28)),
            ),
          ]),
        ],
      );
}

class EarningsCard extends StatelessWidget {
  const EarningsCard(
      {super.key,
      required this.today,
      required this.yesterday,
      required this.hidden,
      required this.onHide,
      required this.onDetails});

  final int today;
  final int yesterday;
  final bool hidden;
  final VoidCallback onHide;
  final VoidCallback onDetails;

  String get compared {
    if (today == yesterday) return 'Same as yesterday';
    if (yesterday == 0) return 'Up from ${naira(0)} yesterday';
    final percent = ((today - yesterday).abs() * 100 / yesterday).round();
    return '$percent% ${today > yesterday ? 'more' : 'less'} than yesterday';
  }

  @override
  Widget build(BuildContext context) => Container(
        height: 184,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFF6F2FF), Color(0xFFE7DCFF)]),
          boxShadow: const [
            BoxShadow(color: Color(0x268C5CCC), blurRadius: 18, offset: Offset(0, 8))
          ],
        ),
        child: Stack(children: [
          Positioned(
            right: 8,
            top: 4,
            child: Floating(child: Image.asset('assets/images/hero_rider.png', height: 124)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 14, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(Icons.account_balance_wallet_rounded, color: purple),
                const SizedBox(width: 8),
                const Text("Today's Earnings",
                    style: TextStyle(color: navy, fontWeight: FontWeight.w700)),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: hidden ? 'Show earnings' : 'Hide earnings',
                  onPressed: onHide,
                  icon: Icon(
                      hidden ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                      color: navy,
                      size: 20),
                ),
              ]),
              // Counts up to the new amount whenever it changes.
              // Shrinks long amounts so they never run into the rider picture.
              Padding(
                padding: const EdgeInsets.only(right: 122),
                child: SizedBox(
                  height: 46,
                  width: double.infinity,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: today.toDouble()),
                      duration: const Duration(milliseconds: 900),
                      curve: Curves.easeOutCubic,
                      builder: (_, v, __) => Text(
                          hidden ? '₦ ••••' : naira(v.roundToDouble()),
                          style: const TextStyle(
                              color: navy,
                              fontSize: 40,
                              height: 1.1,
                              fontWeight: FontWeight.w800)),
                    ),
                  ),
                ),
              ),
              const Spacer(),
              Row(children: [
                const Icon(Icons.trending_up_rounded, color: green, size: 20),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(hidden ? 'Hidden' : compared,
                      maxLines: 2,
                      style: const TextStyle(color: navy, fontSize: 13)),
                ),
                FilledButton(
                  onPressed: onDetails,
                  style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 40),
                      backgroundColor: orange,
                      foregroundColor: Colors.white,
                      shape: const StadiumBorder()),
                  child: const Text('View Details  ›'),
                ),
              ]),
            ]),
          ),
        ]),
      );
}

class StatTile extends StatelessWidget {
  const StatTile(
      {super.key,
      required this.icon,
      required this.value,
      required this.label,
      this.color = purple});

  final IconData icon;
  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          height: 118,
          padding: const EdgeInsets.all(8),
          decoration: softCard(),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, color: color, size: 30),
            const SizedBox(height: 4),
            FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(value,
                    style: const TextStyle(
                        color: navy, fontSize: 19, fontWeight: FontWeight.w800))),
            Text(label,
                textAlign: TextAlign.center,
                maxLines: 2,
                style: const TextStyle(color: navy, fontSize: 12, height: 1.15)),
          ]),
        ),
      );
}

class OnlineCard extends StatelessWidget {
  const OnlineCard({super.key, required this.online, required this.onChanged});

  final bool online;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 350),
        padding: const EdgeInsets.fromLTRB(18, 14, 12, 14),
        decoration: softCard(color: online ? const Color(0xFFE9F9EF) : Colors.white),
        child: Row(children: [
          Icon(online ? Icons.wifi_rounded : Icons.wifi_off_rounded,
              color: online ? green : muted, size: 34),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(online ? 'ONLINE' : 'OFFLINE',
                  style: TextStyle(
                      color: online ? green : navy,
                      fontSize: 17,
                      fontWeight: FontWeight.w800)),
              Text(
                  online
                      ? "You're available for delivery requests."
                      : 'Go online to receive requests.',
                  style: const TextStyle(color: navy, fontSize: 12)),
            ]),
          ),
          Switch(
              value: online,
              activeTrackColor: green,
              activeThumbColor: Colors.white,
              onChanged: onChanged),
        ]),
      );
}

/// Shown when there are no requests: the scooter in front of a soft city.
class WaitingForRequests extends StatelessWidget {
  const WaitingForRequests({super.key, required this.online});

  final bool online;

  @override
  Widget build(BuildContext context) => Column(children: [
        SizedBox(
          height: 180,
          width: double.infinity,
          child: Stack(alignment: Alignment.bottomCenter, children: [
            Positioned.fill(child: CustomPaint(painter: _CityPainter())),
            Positioned(
              top: 0,
              right: 80,
              child: Floating(
                  distance: 10,
                  child: const Icon(Icons.location_on, color: orange, size: 46)),
            ),
            Floating(child: Image.asset('assets/images/bike.png', height: 160)),
          ]),
        ),
        const SizedBox(height: 8),
        Text(online ? 'Waiting for your next delivery!' : "You're offline",
            textAlign: TextAlign.center,
            style: const TextStyle(color: navy, fontSize: 17, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(
            online
                ? 'New delivery requests will appear here\nwhen businesses need a rider.'
                : 'Switch to online to see delivery requests.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: muted)),
      ]);
}

class _CityPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final ground = size.height - 14;
    final building = Paint()..color = const Color(0xFFE4DBFB);
    const heights = [52.0, 78.0, 62.0, 104.0, 86.0, 122.0, 70.0, 96.0, 58.0, 84.0, 48.0];
    final step = size.width / (heights.length + 2);
    for (var i = 0; i < heights.length; i++) {
      canvas.drawRRect(
          RRect.fromRectAndCorners(
              Rect.fromLTWH(step * (i + 1), ground - heights[i], step * 0.8, heights[i]),
              topLeft: const Radius.circular(4),
              topRight: const Radius.circular(4)),
          building);
    }
    for (final x in [size.width * 0.12, size.width * 0.88]) {
      canvas.drawRect(Rect.fromLTWH(x - 2, ground - 28, 4, 28),
          Paint()..color = const Color(0xFFB08968));
      canvas.drawOval(Rect.fromCenter(center: Offset(x, ground - 42), width: 26, height: 40),
          Paint()..color = const Color(0xFF7BC67E));
    }
    canvas.drawLine(
        Offset(size.width * 0.04, ground),
        Offset(size.width * 0.96, ground),
        Paint()
          ..color = const Color(0xFFD8CCF8)
          ..strokeWidth = 2);
  }

  @override
  bool shouldRepaint(_CityPainter old) => false;
}

class ActivityCard extends StatelessWidget {
  const ActivityCard({super.key, required this.items, required this.onSeeAll});

  final List<Activity> items;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(16, 6, 10, 14),
        decoration: BoxDecoration(color: lavender, borderRadius: BorderRadius.circular(20)),
        child: Column(children: [
          Row(children: [
            const Icon(Icons.bar_chart_rounded, color: orange),
            const SizedBox(width: 8),
            const Expanded(
                child: Text('Your Activity',
                    style: TextStyle(color: navy, fontWeight: FontWeight.w800))),
            TextButton(onPressed: onSeeAll, child: const Text('See All →')),
          ]),
          if (items.isEmpty)
            const Align(
                alignment: Alignment.centerLeft,
                child: Text('Nothing yet today.', style: TextStyle(color: muted)))
          else
            ActivityRow(items.first),
        ]),
      );
}

class ActivityRow extends StatelessWidget {
  const ActivityRow(this.item, {super.key});

  final Activity item;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: item.job == null ? null : () => openReceipt(context, item.job!),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(children: [
            const Icon(Icons.check_circle, color: green),
            const SizedBox(width: 10),
            Expanded(child: Text(item.text, style: const TextStyle(color: navy))),
            Text(item.time, style: const TextStyle(color: muted, fontSize: 12)),
            if (item.job != null) const Icon(Icons.chevron_right_rounded, color: muted, size: 18),
            const SizedBox(width: 6),
          ]),
        ),
      );
}

/// Shown on the Deliveries tab before the first delivery.
class NoDeliveries extends StatelessWidget {
  const NoDeliveries({super.key});

  @override
  Widget build(BuildContext context) => Column(children: [
        const SizedBox(height: 24),
        Floating(child: Image.asset('assets/images/no_deliveries.png', height: 260)),
        const SizedBox(height: 16),
        const Text('No deliveries yet',
            style: TextStyle(color: navy, fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        const Text('Your deliveries will appear here.', style: TextStyle(color: muted)),
      ]);
}
