import 'package:flutter/material.dart';
import 'main.dart';
import 'motion.dart';

class Earnings extends StatefulWidget {
  const Earnings({super.key, required this.jobs});
  final List<Map<String, dynamic>> jobs;
  @override
  State<Earnings> createState() => _EarningsState();
}

class _EarningsState extends State<Earnings> {
  int range = 0;

  DateTime at(Map<String, dynamic> j) =>
      DateTime.parse(j['delivered_at'] as String).toLocal();

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final from = [
      DateTime(now.year, now.month, now.day - now.weekday + 1),
      DateTime(now.year, now.month),
      DateTime(2000)
    ][range];
    final list = widget.jobs
        .where((j) =>
            j['rider_stage'] != null &&
            j['delivered_at'] != null &&
            !at(j).isBefore(from))
        .toList()
      ..sort((a, b) => at(b).compareTo(at(a)));
    final total = list.fold<int>(0, (s, j) => s + (j['fee'] as int));
    // Bars: days of this week, weeks of this month, or months of this year.
    final labels = [
      ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'],
      ['W1', 'W2', 'W3', 'W4', 'W5'],
      ['J', 'F', 'M', 'A', 'M', 'J', 'J', 'A', 'S', 'O', 'N', 'D']
    ][range];
    final values = List<int>.filled(labels.length, 0);
    for (final j in list) {
      final d = at(j);
      if (range == 2 && d.year != now.year) continue;
      final i = [d.weekday - 1, (d.day - 1) ~/ 7, d.month - 1][range];
      values[i] += j['fee'] as int;
    }
    final top = values.fold<int>(1, (m, v) => v > m ? v : m);
    return SafeArea(
      child: ListView(padding: const EdgeInsets.all(18), children: [
        const Text('Earnings',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
              color: purple, borderRadius: BorderRadius.circular(18)),
          child: Text('Total Earnings\n₦$total',
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 26,
                  fontWeight: FontWeight.w800)),
        ),
        const SizedBox(height: 12),
        Wrap(alignment: WrapAlignment.center, spacing: 8, children: [
          for (final (i, label)
              in ['This Week', 'This Month', 'All Time'].indexed)
            ChoiceChip(
                label: Text(label),
                selected: range == i,
                onSelected: (_) => setState(() => range = i)),
        ]),
        const SizedBox(height: 16),
        SizedBox(
          height: 150,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (var i = 0; i < values.length; i++)
              Expanded(
                child:
                    Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  AnimatedContainer(
                      duration: const Duration(milliseconds: 500),
                      curve: Curves.easeOutCubic,
                      height: 4 + 116 * values[i] / top,
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: BoxDecoration(
                          color: purple,
                          borderRadius: BorderRadius.circular(6))),
                  Text(labels[i], style: const TextStyle(fontSize: 11)),
                ]),
              ),
          ]),
        ),
        const SizedBox(height: 16),
        const Text('Recent Activity',
            style: TextStyle(fontWeight: FontWeight.w800)),
        if (list.isEmpty) const Text('No earnings yet.'),
        for (final j in list)
          Appear(
            child: ListTile(
              leading: const Icon(Icons.check_circle, color: Colors.green),
              title: Text('Delivery #${j['code']}'),
              subtitle: Text('${at(j).day}/${at(j).month}/${at(j).year}'),
              trailing: Text('+ ₦${j['fee']}'),
            ),
          ),
      ]),
    );
  }
}
