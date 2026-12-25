import 'package:flutter/material.dart';
import 'dashboard.dart';
import 'earnings_chart.dart';
import 'job.dart';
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

  Widget _tile(String value, String label, {int? money}) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
          decoration: softCard(),
          child: Column(children: [
            FittedBox(
                child: money == null
                    ? Text(value,
                        style: const TextStyle(color: navy, fontWeight: FontWeight.w800))
                    : Money(money,
                        style: const TextStyle(color: navy, fontWeight: FontWeight.w800))),
            Text(label, style: const TextStyle(color: muted, fontSize: 11)),
          ]),
        ),
      );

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
    final current = [now.weekday - 1, (now.day - 1) ~/ 7, now.month - 1][range];
    return SafeArea(
      child: ListView(padding: const EdgeInsets.all(18), children: [
        const Text('Earnings',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
              gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF9C6CD4), Color(0xFF5C347C)]),
              borderRadius: BorderRadius.circular(22)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Row(children: [
              Expanded(
                  child: Text('Total Earnings', style: TextStyle(color: Colors.white70))),
              Icon(Icons.account_balance_wallet_rounded, color: Colors.white70),
            ]),
            const SizedBox(height: 14),
            FittedBox(
                child: Money(total,
                    style: const TextStyle(
                        color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800))),
          ]),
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
        EarningsChart(labels: labels, values: values, current: current),
        const SizedBox(height: 12),
        Row(children: [
          _tile('${list.length}', 'Deliveries'),
          const SizedBox(width: 8),
          _tile('', 'Average', money: list.isEmpty ? 0 : total ~/ list.length),
          const SizedBox(width: 8),
          _tile('', money: values.fold<int>(0, (a, b) => a > b ? a : b),
              ['Best day', 'Best week', 'Best month'][range]),
        ]),
        const SizedBox(height: 16),
        const Text('Recent Activity',
            style: TextStyle(fontWeight: FontWeight.w800)),
        if (list.isEmpty) const Text('No earnings yet.'),
        for (final j in list)
          Appear(
            child: Container(
              margin: const EdgeInsets.only(top: 8),
              decoration: softCard(),
              child: Material(
                type: MaterialType.transparency,
                child: ListTile(
                dense: true,
                onTap: () => openReceipt(context, j),
                leading: const CircleAvatar(
                    backgroundColor: lavender,
                    child: Icon(Icons.check_rounded, color: purple)),
                title: Text('Delivery #${j['code']}',
                    style: const TextStyle(color: navy, fontWeight: FontWeight.w800)),
                subtitle: Text('${at(j).day}/${at(j).month}/${at(j).year}'),
                trailing: Text('+ ${naira(j['fee'] as int)}',
                    style: const TextStyle(color: green, fontWeight: FontWeight.w800)),
              ),
              ),
            ),
          ),
      ]),
    );
  }
}
