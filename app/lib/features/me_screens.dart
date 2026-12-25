import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/providers.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../widgets/common.dart';
import '../widgets/profile_form.dart';

class MeScreen extends ConsumerWidget {
  const MeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l.navMe)),
      body: ref
          .watch(meProvider)
          .when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Notice(l.error(e), action: l.retry, onAction: () => ref.invalidate(meProvider)),
            data: (me) => ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            StarAvatar(me.profile.firstName, size: 64),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${me.profile.firstName} ${me.profile.lastName}',
                                    style: context.text.titleLarge,
                                  ),
                                  Text(me.email, style: context.text.bodyMedium!.copyWith(color: Palette.slate)),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        OutlinedButton(onPressed: () => context.push('/edit'), child: Text(l.editProfile)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Text(l.language, style: context.text.titleMedium),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'fr', label: Text('Français')),
                    ButtonSegment(value: 'ar', label: Text('العربية')),
                  ],
                  selected: {context.isArabic ? 'ar' : 'fr'},
                  onSelectionChanged: (s) => ref.read(localeProvider.notifier).set(s.first),
                ),
                const SizedBox(height: 24),
                Text(l.privacy, style: context.text.titleMedium),
                const SizedBox(height: 8),
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.copy_all_outlined),
                        title: Text(l.exportData),
                        onTap: () => _export(context, ref),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.delete_outline, color: Palette.danger),
                        title: Text(l.deleteAccount, style: const TextStyle(color: Palette.danger)),
                        onTap: () => showDialog<void>(context: context, builder: (_) => const _DeleteDialog()),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                ActionButton(
                  label: l.logout,
                  outlined: true,
                  onPressed: () => ref.read(sessionProvider.notifier).logout(),
                ),
              ],
            ),
          ),
    );
  }

  Future<void> _export(BuildContext context, WidgetRef ref) async {
    final l = context.l10n;
    try {
      await Clipboard.setData(ClipboardData(text: await ref.read(apiProvider).exportData()));
      if (context.mounted) context.snack(l.exported);
    } on ApiError catch (e) {
      if (context.mounted) context.snack(l.error(e));
    }
  }
}

class _DeleteDialog extends ConsumerStatefulWidget {
  const _DeleteDialog();
  @override
  ConsumerState<_DeleteDialog> createState() => _DeleteDialogState();
}

class _DeleteDialogState extends ConsumerState<_DeleteDialog> {
  final _password = TextEditingController();
  Object? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    final navigator = Navigator.of(context);
    try {
      await ref.read(sessionProvider.notifier).deleteAccount(_password.text);
      navigator.pop();
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return AlertDialog(
      title: Text(l.deleteAccount),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l.deleteBody),
            const SizedBox(height: 16),
            TextField(
              controller: _password,
              obscureText: true,
              decoration: InputDecoration(labelText: l.password, errorText: _error == null ? null : l.error(_error!)),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l.cancel)),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: Palette.danger),
          onPressed: _delete,
          child: Text(l.deleteAccount),
        ),
      ],
    );
  }
}

class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen(this.profile, {super.key});
  final MyProfile profile;
  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  final _form = GlobalKey<FormState>();
  late final _draft = ProfileDraft(widget.profile);

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final l = context.l10n;
    await ref.read(apiProvider).updateProfile(_draft.build());
    if (!mounted) return;
    ref.invalidate(meProvider);
    ref.invalidate(discoverProvider);
    context.pop();
    context.snack(l.saved);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l.editProfile)),
      body: Form(
        key: _form,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              IdentityFields(_draft),
              const SizedBox(height: 24),
              ProjectFields(_draft),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l.visible),
                value: _draft.visible,
                onChanged: (v) => setState(() => _draft.visible = v),
              ),
              const SizedBox(height: 16),
              ActionButton(label: l.save, onPressed: _save),
            ],
          ),
        ),
      ),
    );
  }
}
