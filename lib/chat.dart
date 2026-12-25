import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _purple = Color(0xFF8C5CCC);
SupabaseClient get _db => Supabase.instance.client;

/// Unread message counts by delivery, refreshed while something is showing them.
final chatUnread = ValueNotifier<Map<String, int>>({});
Timer? _unreadTimer;
int _watchers = 0;

Future<void> refreshUnread() async {
  try {
    final rows = await _db.rpc('chat_unread') as List;
    chatUnread.value = {
      for (final r in rows) r['delivery_id'] as String: r['unread'] as int
    };
  } catch (_) {
    // Offline, or the chat script has not been run.
  }
}

/// A red "new messages" count for one delivery. Shows nothing when all are read.
class UnreadBadge extends StatefulWidget {
  const UnreadBadge(this.deliveryId, {super.key});

  final String deliveryId;

  @override
  State<UnreadBadge> createState() => _UnreadBadgeState();
}

class _UnreadBadgeState extends State<UnreadBadge> {
  @override
  void initState() {
    super.initState();
    if (_watchers++ == 0) {
      refreshUnread();
      _unreadTimer = Timer.periodic(const Duration(seconds: 6), (_) => refreshUnread());
    }
  }

  @override
  void dispose() {
    if (--_watchers == 0) _unreadTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: chatUnread,
        builder: (context, counts, _) {
          final n = counts[widget.deliveryId] ?? 0;
          if (n == 0) return const SizedBox.shrink();
          return Container(
            margin: const EdgeInsets.symmetric(horizontal: 4),
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
                color: const Color(0xFFE53935), borderRadius: BorderRadius.circular(10)),
            child: Text('$n new',
                style: const TextStyle(
                    color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
          );
        },
      );
}

/// The chat between a business and its rider about one delivery.
const _black = Color(0xFF241F1F);

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    required this.deliveryId,
    required this.quickReplies,
    required this.package,
    required this.background,
    required this.card,
    required this.ink,
    required this.muted,
  });

  final String deliveryId;
  final List<String> quickReplies;
  final Widget package;
  final Color background, card, ink, muted;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _input = TextEditingController();
  final _links = <String, Future<String>>{};
  Map<String, dynamic>? _chat;
  String? _error;
  Timer? _timer;
  bool _sending = false, _loading = false;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 3), (_) {
      // Messages only count as read while the chat is really on screen.
      final state = WidgetsBinding.instance.lifecycleState;
      if (state != null && state != AppLifecycleState.resumed) return;
      if (ModalRoute.of(context)?.isCurrent ?? true) _load();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _input.dispose();
    refreshUnread();
    super.dispose();
  }

  Future<String> _link(String bucket, String path) => _links.putIfAbsent(
      '$bucket/$path', () => _db.storage.from(bucket).createSignedUrl(path, 86400));

  Future<void> _load() async {
    if (_loading) return;
    _loading = true;
    try {
      final data = await _db.rpc('chat_open', params: {'p_delivery': widget.deliveryId});
      if (mounted) {
        setState(() {
          _chat = Map<String, dynamic>.from(data as Map);
          _error = null;
        });
      }
    } on PostgrestException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'No connection. Trying again...');
    } finally {
      _loading = false;
    }
  }

  void _toast(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<bool> _send(String body, [String? photo]) async {
    try {
      await _db.rpc('chat_send',
          params: {'p_delivery': widget.deliveryId, 'p_body': body, 'p_photo': photo});
      await _load();
      return true;
    } on PostgrestException catch (e) {
      if (mounted) _toast(e.message);
    } catch (_) {
      if (mounted) _toast('Not sent. Check your connection.');
    }
    return false;
  }

  Future<void> _sendTyped() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    // Keep the words in the box if sending fails.
    if (await _send(text) && mounted && _input.text.trim() == text) _input.clear();
    if (mounted) setState(() => _sending = false);
  }

  Future<void> _sendPhoto() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
              leading: const Icon(Icons.photo_camera_rounded, color: _purple),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(c, ImageSource.camera)),
          ListTile(
              leading: const Icon(Icons.photo_rounded, color: _purple),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(c, ImageSource.gallery)),
        ]),
      ),
    );
    final chat = _chat;
    if (source == null || chat == null || !mounted) return;
    try {
      final picked =
          await ImagePicker().pickImage(source: source, maxWidth: 1280, imageQuality: 70);
      if (picked == null || !mounted) return;
      setState(() => _sending = true);
      final path = '${widget.deliveryId}/${chat['rider']}/${chat['me']}-'
          '${DateTime.now().millisecondsSinceEpoch}.jpg';
      await _db.storage.from('chat-files').uploadBinary(path, await picked.readAsBytes(),
          fileOptions: const FileOptions(contentType: 'image/jpeg'));
      await _send('', path);
    } catch (_) {
      if (mounted) _toast('The photo was not sent. Try again.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget _avatar(Map<String, dynamic> chat) {
    final path = chat['photo'] as String?;
    final name = '${chat['name'] ?? '?'}';
    final initial = Text(name.isEmpty ? '?' : name[0].toUpperCase(),
        style: const TextStyle(color: _purple, fontWeight: FontWeight.w800));
    Widget circle(ImageProvider? image) => CircleAvatar(
          radius: 20,
          backgroundColor: const Color(0xFFF1EAFB),
          foregroundImage: image,
          child: initial,
        );
    if (path == null) return circle(null);
    if (path.startsWith('avatar:')) {
      return circle(AssetImage('assets/images/avatar_${path.substring(7)}.jpg'));
    }
    return FutureBuilder<String>(
      future: _link(chat['bucket'] as String, path),
      builder: (context, link) => circle(link.hasData ? NetworkImage(link.data!) : null),
    );
  }

  Widget _bubble(Map<String, dynamic> m, Map<String, dynamic> chat) {
    final mine = m['sender'] == chat['me'];
    final at = DateTime.parse(m['created_at'] as String).toLocal();
    final now = DateTime.now();
    final today = at.year == now.year && at.month == now.month && at.day == now.day;
    final time = '${today ? '' : '${at.day}/${at.month} '}'
        '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
    final seen = (chat['peer_read'] as num) >= (m['id'] as num);
    final faded = mine ? Colors.white70 : widget.muted;
    final photo = m['photo_path'] as String?;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.76),
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
        decoration: BoxDecoration(
          color: mine ? _black : widget.card,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(mine ? 18 : 4),
            bottomRight: Radius.circular(mine ? 4 : 18),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (photo != null)
              FutureBuilder<String>(
                future: _link('chat-files', photo),
                builder: (context, link) => ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    width: 210,
                    height: 210,
                    child: link.hasData
                        ? GestureDetector(
                            onTap: () => showDialog<void>(
                                context: context,
                                builder: (c) => GestureDetector(
                                    onTap: () => Navigator.pop(c),
                                    child: InteractiveViewer(child: Image.network(link.data!)))),
                            child: Image.network(link.data!, fit: BoxFit.cover),
                          )
                        : const Center(child: CircularProgressIndicator()),
                  ),
                ),
              ),
            if ('${m['body']}'.isNotEmpty)
              Align(
                alignment: Alignment.centerLeft,
                widthFactor: 1,
                child: Text('${m['body']}',
                    style: TextStyle(color: mine ? Colors.white : widget.ink, fontSize: 15)),
              ),
            const SizedBox(height: 3),
            Row(mainAxisSize: MainAxisSize.min, children: [
              Text(time, style: TextStyle(fontSize: 11, color: faded)),
              if (mine) ...[
                const SizedBox(width: 4),
                Icon(seen ? Icons.done_all_rounded : Icons.done_rounded,
                    size: 15, color: seen ? const Color(0xFF7CE0FF) : faded),
              ],
            ]),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final chat = _chat;
    final messages = chat == null ? const [] : (chat['messages'] as List).reversed.toList();
    return Scaffold(
      backgroundColor: widget.background,
      appBar: AppBar(
        backgroundColor: widget.background,
        foregroundColor: widget.ink,
        centerTitle: true,
        leading: Padding(
          padding: const EdgeInsets.all(8),
          child: IconButton(
            tooltip: 'Back',
            padding: EdgeInsets.zero,
            style: IconButton.styleFrom(backgroundColor: widget.card),
            icon: Icon(Icons.arrow_back_rounded, size: 20, color: widget.ink),
            onPressed: () => Navigator.maybePop(context),
          ),
        ),
        title: Column(children: [
          Text('${chat?['name'] ?? 'Chat'}',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: widget.ink)),
          if (chat?['online'] == true)
            const Text('online', style: TextStyle(fontSize: 12, color: Color(0xFF16A34A))),
        ]),
        actions: [
          if (chat != null) Padding(padding: const EdgeInsets.only(right: 12), child: _avatar(chat)),
        ],
      ),
      body: SafeArea(
        child: Column(children: [
          if (chat != null)
            Container(
              margin: const EdgeInsets.fromLTRB(12, 4, 12, 0),
              padding: const EdgeInsets.all(10),
              decoration:
                  BoxDecoration(color: widget.card, borderRadius: BorderRadius.circular(18)),
              child: Row(children: [
                SizedBox.square(dimension: 52, child: widget.package),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${chat['code']}', style: TextStyle(color: widget.ink, fontSize: 13)),
                    Text('₦${chat['fee']}',
                        style: TextStyle(
                            color: widget.ink, fontSize: 17, fontWeight: FontWeight.w800)),
                    Text('${chat['address']}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: widget.muted, fontSize: 12)),
                  ]),
                ),
              ]),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(_error!,
                  textAlign: TextAlign.center, style: TextStyle(color: widget.muted)),
            ),
          Expanded(
            child: chat == null
                ? Center(child: _error == null ? const CircularProgressIndicator() : null)
                : messages.isEmpty
                    ? Center(child: Text('Say hello 👋', style: TextStyle(color: widget.muted)))
                    : ListView.builder(
                        // Newest at the bottom, where the keyboard is.
                        reverse: true,
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                        itemCount: messages.length,
                        itemBuilder: (context, i) =>
                            _bubble(Map<String, dynamic>.from(messages[i] as Map), chat),
                      ),
          ),
          if (chat != null) ...[
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final reply in widget.quickReplies)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ActionChip(
                        backgroundColor: widget.card,
                        label: Text(reply, style: TextStyle(color: widget.ink, fontSize: 13)),
                        onPressed: _sending
                            ? null
                            : () async {
                                setState(() => _sending = true);
                                await _send(reply);
                                if (mounted) setState(() => _sending = false);
                              },
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
              child: Row(children: [
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                        color: widget.card, borderRadius: BorderRadius.circular(28)),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      IconButton(
                        tooltip: 'Send a photo',
                        icon: Icon(Icons.attach_file_rounded, color: widget.muted),
                        onPressed: _sending ? null : _sendPhoto,
                      ),
                      Expanded(
                        child: TextField(
                          controller: _input,
                          minLines: 1,
                          maxLines: 4,
                          maxLength: 1000,
                          textCapitalization: TextCapitalization.sentences,
                          style: TextStyle(color: widget.ink),
                          decoration: const InputDecoration(
                            hintText: 'Write a message',
                            counterText: '',
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ]),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  tooltip: 'Send',
                  style: IconButton.styleFrom(
                      backgroundColor: _black,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(48, 48)),
                  onPressed: _sending ? null : _sendTyped,
                  icon: const Icon(Icons.arrow_upward_rounded),
                ),
              ]),
            ),
          ],
        ]),
      ),
    );
  }
}
