import 'package:flutter/material.dart';
import 'dashboard.dart';
import 'job.dart';
import 'main.dart';

enum _When { any, today, week, month, picked }

/// The Deliveries tab: status tabs, a date filter and a search box.
class DeliveriesTab extends StatefulWidget {
  const DeliveriesTab(
      {super.key,
      required this.jobs,
      required this.card,
      required this.onRefresh,
      this.error});

  final List<Row_> jobs;
  final Widget Function(Row_) card;
  final Future<void> Function() onRefresh;
  final String? error;

  @override
  State<DeliveriesTab> createState() => _DeliveriesTabState();
}

class _DeliveriesTabState extends State<DeliveriesTab> {
  JobState? _state; // null shows all
  _When _when = _When.any;
  DateTimeRange? _range;
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _inDates(Row_ j) {
    if (_when == _When.any) return true;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final at = dateOf(j);
    final from = switch (_when) {
      _When.today => today,
      _When.week => DateTime(now.year, now.month, now.day - 6),
      _When.month => DateTime(now.year, now.month),
      _ => _range!.start,
    };
    final end = _when == _When.picked ? _range!.end : today;
    final to = DateTime(end.year, end.month, end.day + 1);
    return !at.isBefore(from) && at.isBefore(to);
  }

  bool _matches(Row_ j) {
    final q = _search.text.trim().toLowerCase();
    return q.isEmpty ||
        '${j['code']} ${j['business_name']} ${j['recipient_name'] ?? ''} '
                '${j['pickup_address']} ${j['dropoff_address']}'
            .toLowerCase()
            .contains(q);
  }

  Future<void> _pickDates() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2025),
      lastDate: DateTime.now(),
      initialDateRange: _range,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _range = picked;
      _when = _When.picked;
    });
  }

  String get _rangeLabel {
    final r = _range;
    if (_when != _When.picked || r == null) return 'Pick dates';
    String day(DateTime d) => '${d.day}/${d.month}';
    return '${day(r.start)} - ${day(r.end)}';
  }

  Widget _tab(String label, JobState? value) => Expanded(
        child: GestureDetector(
          onTap: () => setState(() => _state = value),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 4),
            decoration: BoxDecoration(
                color: _state == value ? purple : Colors.transparent,
                borderRadius: BorderRadius.circular(24)),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label,
                  style: TextStyle(
                      color: _state == value ? Colors.white : muted,
                      fontWeight: FontWeight.w700)),
            ),
          ),
        ),
      );

  Widget _date(String label, _When value) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text(label),
          selected: _when == value,
          selectedColor: lavender,
          onSelected: (_) =>
              value == _When.picked ? _pickDates() : setState(() => _when = value),
        ),
      );

  void _history() {
    final done = widget.jobs
        .where((j) => const [JobState.completed, JobState.failed, JobState.cancelled]
            .contains(stateOf(j)))
        .toList()
      ..sort((a, b) => dateOf(b).compareTo(dateOf(a)));
    Navigator.push(context,
        MaterialPageRoute<void>(builder: (_) => _History(jobs: done, card: widget.card)));
  }

  @override
  Widget build(BuildContext context) {
    final completed = widget.jobs.where((j) => stateOf(j) == JobState.completed).length;
    final list = widget.jobs
        .where((j) => (_state == null || stateOf(j) == _state) && _inDates(j) && _matches(j))
        .toList();
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: widget.onRefresh,
        child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 40),
            children: [
              if (widget.error != null) Text(widget.error!),
              Row(children: [
                const Text('Deliveries',
                    style: TextStyle(color: navy, fontSize: 24, fontWeight: FontWeight.w800)),
                const SizedBox(width: 10),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                          color: lavender, borderRadius: BorderRadius.circular(20)),
                      child: Text('$completed completed',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: navy, fontSize: 12)),
                    ),
                  ),
                ),
                TextButton.icon(
                    onPressed: _history,
                    icon: const Icon(Icons.history_rounded),
                    label: const Text('History')),
              ]),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(5),
                decoration: softCard(radius: 30),
                child: Row(children: [
                  _tab('All', null),
                  _tab('Completed', JobState.completed),
                  _tab('In Progress', JobState.inProgress),
                  _tab('Pending', JobState.pending),
                ]),
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  _date('Any date', _When.any),
                  _date('Today', _When.today),
                  _date('Last 7 days', _When.week),
                  _date('This month', _When.month),
                  _date(_rangeLabel, _When.picked),
                ]),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                    hintText: 'Search code, name or address',
                    prefixIcon: Icon(Icons.search_rounded),
                    isDense: true),
              ),
              const SizedBox(height: 14),
              if (widget.jobs.isEmpty)
                const NoDeliveries()
              else if (list.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(30),
                  child: Text('No deliveries match these filters.',
                      textAlign: TextAlign.center, style: TextStyle(color: muted)),
                ),
              ...list.map(widget.card),
            ]),
      ),
    );
  }
}

/// Finished deliveries, newest first, under the day they ended.
class _History extends StatelessWidget {
  const _History({required this.jobs, required this.card});

  final List<Row_> jobs;
  final Widget Function(Row_) card;

  @override
  Widget build(BuildContext context) {
    final words = MaterialLocalizations.of(context);
    final rows = <Widget>[];
    String? day;
    for (final j in jobs) {
      final label = words.formatMediumDate(dateOf(j));
      if (label != day) {
        day = label;
        rows.add(Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 8),
          child: Text('$label, ${dateOf(j).year}',
              style: const TextStyle(color: navy, fontWeight: FontWeight.w800)),
        ));
      }
      rows.add(card(j));
    }
    return Scaffold(
      appBar: AppBar(title: const Text('History')),
      body: jobs.isEmpty
          ? const Center(child: Text('Nothing finished yet.'))
          : ListView(padding: const EdgeInsets.all(18), children: rows),
    );
  }
}
