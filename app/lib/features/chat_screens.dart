import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../core/contact_detector.dart';
import '../core/providers.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../widgets/common.dart';
import 'chat_controller.dart';
import 'safety.dart';

class ConversationsScreen extends ConsumerWidget {
  const ConversationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l.navMessages)),
      body: ref
          .watch(conversationsProvider)
          .when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Notice(l.error(e), action: l.retry, onAction: () => ref.invalidate(conversationsProvider)),
            data: (list) => list.isEmpty
                ? Notice(l.noConversations, action: l.goDiscover, onAction: () => context.go('/discover'))
                : RefreshIndicator(
                    onRefresh: () => ref.refresh(conversationsProvider.future),
                    child: ListView.builder(itemCount: list.length, itemBuilder: (_, i) => _ConversationTile(list[i])),
                  ),
          ),
    );
  }
}

class _ConversationTile extends StatelessWidget {
  const _ConversationTile(this.conversation);
  final Conversation conversation;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final unread = conversation.unread;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      leading: StarAvatar(conversation.profile.firstName, size: 52),
      title: Text(conversation.profile.displayName, style: context.text.titleMedium),
      subtitle: UserText(
        conversation.lastMessage?.body ?? l.newMatch,
        maxLines: 1,
        style: TextStyle(
          color: unread > 0 ? Palette.night : Palette.slate,
          fontWeight: unread > 0 ? FontWeight.w600 : FontWeight.w400,
        ),
      ),
      trailing: unread == 0
          ? null
          : Semantics(
              label: l.unreadCount(unread),
              excludeSemantics: true,
              child: Badge(label: Text('$unread'), backgroundColor: Palette.blue),
            ),
      onTap: () => context.push('/chat/${conversation.id}'),
    );
  }
}

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen(this.conversationId, {super.key});
  final String conversationId;
  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _input = TextEditingController();

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final l = context.l10n;
    final text = _input.text.trim();
    if (text.isEmpty) return;
    if (containsContact(text) && !await confirm(context, l.contactTitle, l.contactBody, l.sendAnyway)) return;
    _input.clear();
    await ref.read(chatProvider(widget.conversationId).notifier).send(text);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final chat = ref.watch(chatProvider(widget.conversationId));
    final controller = ref.read(chatProvider(widget.conversationId).notifier);
    final myId = ref.watch(sessionProvider).value;
    final profile = ref
        .watch(conversationsProvider)
        .value
        ?.where((c) => c.id == widget.conversationId)
        .firstOrNull
        ?.profile;
    final pending = chat.outgoing.reversed.toList();
    final count = pending.length + chat.messages.length + (chat.hasMore ? 1 : 0);

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: profile == null
            ? null
            : Row(
                children: [
                  StarAvatar(profile.firstName, size: 40),
                  const SizedBox(width: 10),
                  Expanded(child: Text(profile.displayName, overflow: TextOverflow.ellipsis)),
                ],
              ),
        actions: [if (profile != null) SafetyMenu(profile, onBlocked: () => context.go('/messages'))],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: chat.error != null
                  ? Notice(l.error(chat.error!), action: l.retry, onAction: controller.load)
                  : chat.loading
                  ? const Center(child: CircularProgressIndicator())
                  : count == 0
                  ? Notice(l.newMatch)
                  : ListView.builder(
                      reverse: true,
                      padding: const EdgeInsets.all(16),
                      itemCount: count,
                      itemBuilder: (_, i) {
                        if (i < pending.length) {
                          return _Bubble.outgoing(pending[i], onRetry: () => controller.retry(pending[i]));
                        }
                        final index = i - pending.length;
                        if (index == chat.messages.length) {
                          return Center(
                            child: ActionButton(label: l.loadOlder, outlined: true, onPressed: controller.loadOlder),
                          );
                        }
                        final message = chat.messages[index];
                        return _Bubble(message, isMine: message.senderId == myId);
                      },
                    ),
            ),
            Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      minLines: 1,
                      maxLines: 5,
                      maxLength: 2000,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(hintText: l.writeMessage, counterText: '', isDense: true),
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    tooltip: l.send,
                    color: Palette.blue,
                    icon: const Icon(Icons.send),
                    onPressed: chat.loading || chat.error != null ? null : _send,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  _Bubble(Message message, {required this.isMine})
    : body = message.body,
      time = message.createdAt,
      isRead = message.isRead,
      failed = false,
      onRetry = null;
  _Bubble.outgoing(Outgoing message, {required VoidCallback this.onRetry})
    : body = message.body,
      time = null,
      isRead = false,
      isMine = true,
      failed = message.failed;

  final String body;
  final DateTime? time;
  final bool isMine, isRead, failed;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final foot = failed
        ? l.notSent
        : time == null
        ? '…'
        : [DateFormat.Hm().format(time!), if (isMine && isRead) l.read].join(' · ');
    return Align(
      alignment: isMine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
      child: GestureDetector(
        onTap: failed ? onRetry : null,
        child: Container(
          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .8),
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
          decoration: BoxDecoration(
            color: isMine ? Palette.blue : Colors.white,
            border: isMine ? null : Border.all(color: Palette.line),
            borderRadius: BorderRadiusDirectional.only(
              topStart: const Radius.circular(18),
              topEnd: const Radius.circular(18),
              bottomStart: Radius.circular(isMine ? 18 : 4),
              bottomEnd: Radius.circular(isMine ? 4 : 18),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              UserText(
                body,
                style: context.text.bodyLarge!.copyWith(color: isMine ? Colors.white : Palette.night, height: 1.4),
              ),
              const SizedBox(height: 4),
              Text(
                foot,
                style: context.text.bodySmall!.copyWith(
                  color: failed ? const Color(0xFFFFD98A) : (isMine ? const Color(0xFFD5DAF5) : Palette.slate),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
