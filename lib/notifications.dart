import 'dart:async';
import 'package:flutter/material.dart';
import 'dashboard.dart';
import 'main.dart';

String _ago(String at) {
  final d = DateTime.now().difference(DateTime.parse(at));
  if (d.inMinutes < 1) return 'Just now';
  if (d.inHours < 1) return '${d.inMinutes} min ago';
  if (d.inDays < 1) return '${d.inHours} hr ago';
  return '${d.inDays} ${d.inDays == 1 ? 'day' : 'days'} ago';
}

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<Map<String, dynamic>>? _items;
  final _fresh = <int>{};
  bool _failed = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 10), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final rows = await db.from('notifications').select().order('id', ascending: false).limit(50);
      if (!mounted) return;
      setState(() {
        _items = rows;
        _failed = false;
        _fresh.addAll([for (final n in rows) if (n['read'] != true) n['id'] as int]);
      });
      if (rows.any((n) => n['read'] != true)) {
        await db.rpc('read_notifications', params: {'p_up_to': rows.first['id']});
      }
    } catch (_) {
      if (mounted && _items == null) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Notifications')),
        body: _items == null || _items!.isEmpty
            ? Center(
                child: Text(
                    _failed
                        ? 'Could not load. Check your internet.'
                        : _items == null
                            ? 'Loading...'
                            : 'No notifications yet.',
                    style: const TextStyle(color: muted)))
            : ListView(padding: const EdgeInsets.all(18), children: [
                for (final n in _items!)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Container(
                      decoration: softCard(),
                      child: Material(
                        type: MaterialType.transparency,
                        child: ListTile(
                          leading: Icon(
                              _fresh.contains(n['id'])
                                  ? Icons.notifications_active_rounded
                                  : Icons.notifications_none_rounded,
                              color: purple),
                          title: Text('${n['title']}',
                              style: const TextStyle(color: navy, fontWeight: FontWeight.w800)),
                          subtitle: Text('${n['body']}\n${_ago(n['created_at'] as String)}'),
                          // Requests and deliveries are on the home screen.
                          onTap: () => Navigator.pop(context),
                        ),
                      ),
                    ),
                  ),
              ]),
      );
}
