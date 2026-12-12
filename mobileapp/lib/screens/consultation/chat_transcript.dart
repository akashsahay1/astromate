import 'package:material_ui/material_ui.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';
import '../../common/utils/format.dart' show absoluteUrl;
import '../../models/chat.dart';
import '../../services/api/chat_api_service.dart';
import '../../services/auth/auth_service.dart';
import '../../services/service_locator.dart';

/// Read-only copy of a finished chat, opened from History. The server keeps every message,
/// so a customer can re-read what the astrologer said any time later.
class ChatTranscriptScreen extends StatefulWidget {
  final String sessionId;
  final String title;
  const ChatTranscriptScreen({super.key, required this.sessionId, required this.title});

  @override
  State<ChatTranscriptScreen> createState() => _ChatTranscriptScreenState();
}

class _ChatTranscriptScreenState extends State<ChatTranscriptScreen> {
  List<ChatMessage>? _messages;
  String? _error;
  final _me = getIt<AuthService>().currentUser?.id;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    // ponytail: one page of 500 covers any real consultation; page through if chats ever get longer
    final r = await getIt<ChatApiService>().getMessages(sessionId: widget.sessionId, limit: 500);
    if (!mounted) return;
    setState(() {
      if (r['success'] == true) {
        _messages = List<ChatMessage>.from(r['messages'])..sort((a, b) => a.timestamp.compareTo(b.timestamp));
      } else {
        _error = 'Could not load this chat.';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final list = _messages;
    return Scaffold(
      backgroundColor: B.bg,
      appBar: AppBar(
        title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        backgroundColor: B.bg,
        foregroundColor: B.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
      ),
      body: _error != null
          ? Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(_error!, style: const TextStyle(color: B.mute)),
                const SizedBox(height: 12),
                AmButton('Try again', small: true, onPressed: _load),
              ]),
            )
          : list == null
              ? const Center(child: CircularProgressIndicator(color: B.red))
              : list.isEmpty
                  ? const Center(child: Text('No messages in this chat.', style: TextStyle(color: B.mute)))
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: list.length,
                      itemBuilder: (_, i) => _bubble(list[i]),
                    ),
    );
  }

  Widget _bubble(ChatMessage m) {
    if (m.type == MessageType.system) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text(m.content, textAlign: TextAlign.center, style: const TextStyle(color: B.mute, fontSize: 12)),
      );
    }
    final mine = m.senderId == _me;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
        decoration: BoxDecoration(
          color: mine ? B.red : B.surface,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(mine ? 16 : 5),
            bottomRight: Radius.circular(mine ? 5 : 16),
          ),
          boxShadow: mine ? null : B.sh1,
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
          if (m.type == MessageType.image && m.hasImage)
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(width: 200, height: 200, child: netImage(absoluteUrl(m.imageUrl!), fit: BoxFit.cover)),
            )
          else
            Align(
              alignment: Alignment.centerLeft,
              widthFactor: 1,
              child: Text(m.content, style: TextStyle(fontSize: 14, color: mine ? Colors.white : B.ink, height: 1.4)),
            ),
          const SizedBox(height: 2),
          Text('${m.timestamp.day}/${m.timestamp.month} · ${m.formattedTime}',
              style: TextStyle(fontSize: 10, color: mine ? Colors.white.withValues(alpha: 0.75) : B.mute)),
        ]),
      ),
    );
  }
}
