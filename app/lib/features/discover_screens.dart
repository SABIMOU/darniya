import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/providers.dart';
import '../core/theme.dart';
import '../data/models.dart';
import '../widgets/common.dart';
import 'safety.dart';

class DiscoverScreen extends ConsumerWidget {
  const DiscoverScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    Future<void> refresh() => ref.refresh(discoverProvider.future);
    return Scaffold(
      appBar: AppBar(
        title: Text(l.navDiscover),
        actions: [IconButton(tooltip: l.filters, icon: const Icon(Icons.tune), onPressed: () => _showFilters(context))],
      ),
      body: ref
          .watch(discoverProvider)
          .when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Notice(l.error(e), action: l.retry, onAction: refresh),
            data: (list) => list.isEmpty
                ? Notice(
                    l.noSuggestions,
                    hint: l.noSuggestionsHint,
                    action: l.filters,
                    onAction: () => _showFilters(context),
                  )
                : RefreshIndicator(
                    onRefresh: refresh,
                    child: ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                      itemCount: list.length + 1,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (_, i) => i == 0
                          ? Text(l.discoverTitle, style: context.text.bodyLarge!.copyWith(color: Palette.slate))
                          : _SuggestionCard(list[i - 1]),
                    ),
                  ),
          ),
    );
  }

  void _showFilters(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => const _FilterSheet(),
  );
}

class _SuggestionCard extends StatelessWidget {
  const _SuggestionCard(this.suggestion);
  final Suggestion suggestion;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = suggestion.profile;
    return Card(
      child: InkWell(
        onTap: () => context.push('/profile', extra: suggestion),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  StarAvatar(p.firstName, size: 60),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(p.firstName, style: context.text.titleLarge),
                        Text(
                          '${l.years(p.age)} · ${p.city}',
                          style: context.text.bodyMedium!.copyWith(color: Palette.slate),
                        ),
                      ],
                    ),
                  ),
                  ScoreStar(suggestion.score, size: 60),
                ],
              ),
              const SizedBox(height: 14),
              UserText(p.bio, maxLines: 3, style: context.text.bodyLarge!.copyWith(height: 1.45)),
              const SizedBox(height: 14),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final reason in suggestion.reasons.take(2)) Tag(l.reasonName(reason)),
                  if (p.isDemo) Tag.fictional(l.fictional),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilterSheet extends ConsumerStatefulWidget {
  const _FilterSheet();
  @override
  ConsumerState<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends ConsumerState<_FilterSheet> {
  static const _cities = ['Casablanca', 'Rabat', 'Marrakech', 'Fès', 'Tanger', 'Agadir', 'Meknès', 'Oujda'];
  late final _current = ref.read(filterProvider);
  late var _ages = RangeValues(_current.minAge.toDouble(), _current.maxAge.toDouble());
  late var _city = _current.city;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${l.ageRange} : ${_ages.start.round()} – ${l.years(_ages.end.round())}',
              style: context.text.titleMedium,
            ),
            RangeSlider(values: _ages, min: 18, max: 80, divisions: 62, onChanged: (v) => setState(() => _ages = v)),
            const SizedBox(height: 8),
            Text(l.city, style: context.text.titleMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final city in [null, ..._cities])
                  ChoiceChip(
                    label: Text(city ?? l.allCities),
                    selected: _city == city,
                    onSelected: (_) => setState(() => _city = city),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () {
                ref
                    .read(filterProvider.notifier)
                    .set(DiscoverFilter(minAge: _ages.start.round(), maxAge: _ages.end.round(), city: _city));
                Navigator.pop(context);
              },
              child: Text(l.apply),
            ),
          ],
        ),
      ),
    );
  }
}

/// Fiche complète, avec les raisons du score.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen(this.suggestion, {super.key});
  final Suggestion suggestion;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final p = suggestion.profile;
    return Scaffold(
      appBar: AppBar(actions: [SafetyMenu(p, onBlocked: () => context.go('/discover'))]),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          ProfileDetails(p),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(l.whyMatch, style: context.text.titleMedium)),
                      ScoreStar(suggestion.score, size: 64),
                    ],
                  ),
                  for (final reason in suggestion.reasons)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          const Icon(Icons.check, size: 20, color: Palette.blue),
                          const SizedBox(width: 10),
                          Expanded(child: Text(l.reasonName(reason), style: context.text.bodyLarge)),
                        ],
                      ),
                    ),
                  const SizedBox(height: 4),
                  Text(l.scoreHelp, style: context.text.bodySmall!.copyWith(color: Palette.slate)),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: FilledButton(onPressed: () => _request(context, ref), child: Text(l.sendRequest)),
      ),
    );
  }

  Future<void> _request(BuildContext context, WidgetRef ref) async {
    final l = context.l10n;
    final sent = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _RequestSheet(suggestion.profile),
    );
    if (sent != true || !context.mounted) return;
    ref.invalidate(discoverProvider);
    ref.invalidate(interestsProvider);
    context.pop();
    context.snack(l.requestSent);
  }
}

class _RequestSheet extends ConsumerStatefulWidget {
  const _RequestSheet(this.profile);
  final PublicProfile profile;
  @override
  ConsumerState<_RequestSheet> createState() => _RequestSheetState();
}

class _RequestSheetState extends ConsumerState<_RequestSheet> {
  final _note = TextEditingController();
  Object? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    try {
      await ref.read(apiProvider).sendInterest(widget.profile.id, _note.text);
      if (mounted) Navigator.pop(context, true);
    } on ApiError catch (e) {
      // Un message en bas d'écran serait caché derrière cette feuille.
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(context.l10n.requestTo(widget.profile.firstName), style: context.text.titleLarge),
        const SizedBox(height: 16),
        TextField(
          controller: _note,
          maxLength: 300,
          minLines: 3,
          maxLines: 5,
          decoration: InputDecoration(
            labelText: context.l10n.noteLabel,
            alignLabelWithHint: true,
            errorText: _error == null ? null : context.l10n.error(_error!),
          ),
        ),
        const SizedBox(height: 8),
        ActionButton(label: context.l10n.send, onPressed: _send),
      ],
    ),
  );
}

class ProfileDetails extends StatelessWidget {
  const ProfileDetails(this.profile, {super.key});
  final PublicProfile profile;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = profile;
    Widget line(String label, String value) => Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: context.text.bodySmall!.copyWith(color: Palette.slate)),
          Text(value, style: context.text.bodyLarge),
        ],
      ),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                StarAvatar(p.firstName, size: 76),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.displayName, style: context.text.headlineMedium),
                      Text(
                        '${l.years(p.age)} · ${p.city}',
                        style: context.text.bodyLarge!.copyWith(color: Palette.slate),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (p.isDemo) ...[const SizedBox(height: 12), Tag.fictional(l.fictional)],
            const SizedBox(height: 16),
            UserText(p.bio, style: context.text.bodyLarge!.copyWith(height: 1.5)),
            const SizedBox(height: 4),
            line(l.horizonLabel, l.horizonName(p.horizon)),
            line(l.childrenLabel, l.childrenName(p.children)),
            line(l.maritalStatus, l.maritalName(p.maritalStatus)),
            if (p.profession.isNotEmpty) line(l.profession, p.profession),
            if (p.priorities.isNotEmpty) line(l.prioritiesLabel, p.priorities.map(l.priorityName).join(' · ')),
            if (p.canRelocate) ...[const SizedBox(height: 14), Tag(l.canRelocateShort)],
          ],
        ),
      ),
    );
  }
}
