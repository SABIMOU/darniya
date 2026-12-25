import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/providers.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../widgets/common.dart';
import 'discover_screens.dart';
import 'safety.dart';

class RequestsScreen extends ConsumerWidget {
  const RequestsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l.navRequests),
          bottom: TabBar(
            tabs: [
              Tab(text: l.received),
              Tab(text: l.sent),
            ],
          ),
        ),
        body: ref
            .watch(interestsProvider)
            .when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Notice(l.error(e), action: l.retry, onAction: () => ref.invalidate(interestsProvider)),
              data: (data) => TabBarView(
                children: [
                  _RequestList(data.received, empty: l.noReceived, isReceived: true),
                  _RequestList(data.sent, empty: l.noSent, isReceived: false),
                ],
              ),
            ),
      ),
    );
  }
}

class _RequestList extends ConsumerWidget {
  const _RequestList(this.items, {required this.empty, required this.isReceived});
  final List<Interest> items;
  final String empty;
  final bool isReceived;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    if (items.isEmpty) return Notice(empty, action: l.goDiscover, onAction: () => context.go('/discover'));
    return RefreshIndicator(
      onRefresh: () => ref.refresh(interestsProvider.future),
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (_, i) => _RequestCard(items[i], isReceived: isReceived),
      ),
    );
  }
}

class _RequestCard extends ConsumerWidget {
  const _RequestCard(this.interest, {required this.isReceived});
  final Interest interest;
  final bool isReceived;

  Future<void> _answer(BuildContext context, WidgetRef ref, bool accept) async {
    final conversation = await ref.read(apiProvider).answerInterest(interest.id, accept: accept);
    ref.invalidate(interestsProvider);
    ref.invalidate(conversationsProvider);
    if (conversation != null && context.mounted) context.push('/chat/$conversation');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final p = interest.profile;
    return Card(
      child: InkWell(
        onTap: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          showDragHandle: true,
          useSafeArea: true,
          builder: (sheet) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                SafetyMenu(p, onBlocked: () => Navigator.pop(sheet)),
                ProfileDetails(p),
              ],
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  StarAvatar(p.firstName),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(p.displayName, style: context.text.titleMedium),
                        Text(
                          '${l.years(p.age)} · ${p.city}',
                          style: context.text.bodyMedium!.copyWith(color: Palette.slate),
                        ),
                      ],
                    ),
                  ),
                  if (!isReceived) Tag(l.statusName(interest.status)) else if (p.isDemo) Tag.fictional(l.fictional),
                ],
              ),
              if (interest.note.isNotEmpty) ...[
                const SizedBox(height: 12),
                UserText(interest.note, style: context.text.bodyLarge!.copyWith(height: 1.45)),
              ],
              if (isReceived) ...[
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: ActionButton(
                        label: l.decline,
                        outlined: true,
                        onPressed: () => _answer(context, ref, false),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ActionButton(label: l.accept, onPressed: () => _answer(context, ref, true)),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
