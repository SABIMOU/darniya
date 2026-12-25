import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/providers.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../widgets/common.dart';

/// Demande confirmation. L'action confirmée est nommée par son verbe.
Future<bool> confirm(BuildContext context, String title, String body, String action, {bool danger = false}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(context.l10n.cancel)),
          TextButton(
            style: danger ? TextButton.styleFrom(foregroundColor: Palette.danger) : null,
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

/// Signaler ou bloquer, accessible depuis chaque profil et chaque conversation.
class SafetyMenu extends ConsumerWidget {
  const SafetyMenu(this.profile, {super.key, required this.onBlocked});
  final PublicProfile profile;
  final VoidCallback onBlocked;

  @override
  Widget build(BuildContext context, WidgetRef ref) => PopupMenuButton<Future<void> Function()>(
    tooltip: context.l10n.moreActions,
    onSelected: (action) async {
      try {
        await action();
      } on ApiError catch (e) {
        if (context.mounted) context.snack(context.l10n.error(e));
      }
    },
    itemBuilder: (_) => [
      PopupMenuItem(value: () => _report(context, ref), child: Text(context.l10n.report)),
      PopupMenuItem(value: () => _block(context, ref), child: Text(context.l10n.block)),
    ],
  );

  Future<void> _report(BuildContext context, WidgetRef ref) async {
    final l = context.l10n;
    final reason = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(l.report),
        children: [
          for (final code in reportReasons)
            SimpleDialogOption(onPressed: () => Navigator.pop(context, code), child: Text(l.reportName(code))),
        ],
      ),
    );
    if (reason == null) return;
    await ref.read(apiProvider).report(profile.id, reason);
    if (context.mounted) context.snack(l.reportSent);
  }

  Future<void> _block(BuildContext context, WidgetRef ref) async {
    final l = context.l10n;
    if (!await confirm(context, l.block, l.blockBody, l.block, danger: true)) return;
    await ref.read(apiProvider).block(profile.id);
    if (!context.mounted) return;
    ref.invalidate(discoverProvider);
    ref.invalidate(interestsProvider);
    ref.invalidate(conversationsProvider);
    context.snack(l.blocked);
    onBlocked();
  }
}
