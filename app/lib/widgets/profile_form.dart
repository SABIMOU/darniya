import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import 'common.dart';

/// Saisie en cours d'un profil, partagée par l'inscription et la modification.
class ProfileDraft {
  ProfileDraft([MyProfile? p])
    : firstName = TextEditingController(text: p?.firstName),
      lastName = TextEditingController(text: p?.lastName),
      city = TextEditingController(text: p?.city),
      profession = TextEditingController(text: p?.profession),
      bio = TextEditingController(text: p?.bio),
      gender = p?.gender,
      birthDate = p?.birthDate,
      maritalStatus = p?.maritalStatus ?? 'single',
      horizon = p?.horizon ?? 'one_year',
      children = p?.children ?? 'open',
      canRelocate = p?.canRelocate ?? false,
      priorities = {...?p?.priorities},
      visible = p?.visible ?? true;

  final TextEditingController firstName, lastName, city, profession, bio;
  String? gender;
  DateTime? birthDate;
  String maritalStatus, horizon, children;
  bool canRelocate, visible;
  final Set<String> priorities;

  MyProfile build() => MyProfile(
    firstName: firstName.text.trim(),
    lastName: lastName.text.trim(),
    gender: gender!,
    birthDate: birthDate!,
    city: city.text.trim(),
    maritalStatus: maritalStatus,
    horizon: horizon,
    children: children,
    profession: profession.text.trim(),
    bio: bio.text.trim(),
    canRelocate: canRelocate,
    priorities: priorities.toList(),
    visible: visible,
  );

  void dispose() {
    for (final c in [firstName, lastName, city, profession, bio]) {
      c.dispose();
    }
  }
}

const _gap = SizedBox(height: 16);

String? Function(String?) requiredField(BuildContext context) =>
    (v) => v == null || v.trim().isEmpty ? context.l10n.required : null;

class IdentityFields extends StatelessWidget {
  const IdentityFields(this.draft, {super.key});
  final ProfileDraft draft;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          controller: draft.firstName,
          maxLength: 50,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(labelText: l.firstName, counterText: ''),
          validator: requiredField(context),
        ),
        _gap,
        TextFormField(
          controller: draft.lastName,
          maxLength: 50,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(labelText: l.lastName, helperText: l.lastNameHelp, counterText: ''),
          validator: requiredField(context),
        ),
        _gap,
        TextFormField(
          controller: draft.city,
          maxLength: 60,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(labelText: l.city, counterText: ''),
          validator: requiredField(context),
        ),
        _gap,
        TextFormField(
          controller: draft.profession,
          maxLength: 80,
          decoration: InputDecoration(labelText: l.profession, counterText: ''),
        ),
      ],
    );
  }
}

class ProjectFields extends StatefulWidget {
  const ProjectFields(this.draft, {super.key});
  final ProfileDraft draft;

  @override
  State<ProjectFields> createState() => _ProjectFieldsState();
}

class _ProjectFieldsState extends State<ProjectFields> {
  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final d = widget.draft;

    Widget choice(
      String title,
      List<String> codes,
      String value,
      String Function(String) name,
      ValueChanged<String> set,
    ) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: context.text.titleMedium),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final code in codes)
              ChoiceChip(
                label: Text(name(code)),
                selected: code == value,
                onSelected: (_) => setState(() => set(code)),
              ),
          ],
        ),
        const SizedBox(height: 20),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        choice(l.horizon, horizons, d.horizon, l.horizonName, (v) => d.horizon = v),
        choice(l.children, childrenWishes, d.children, l.childrenName, (v) => d.children = v),
        choice(l.maritalStatus, maritalStatuses, d.maritalStatus, l.maritalName, (v) => d.maritalStatus = v),
        Text(l.priorities, style: context.text.titleMedium),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final code in allPriorities)
              FilterChip(
                label: Text(l.priorityName(code)),
                selected: d.priorities.contains(code),
                // Au-delà de trois, il faut d'abord en retirer une.
                onSelected: d.priorities.length < 3 || d.priorities.contains(code)
                    ? (on) => setState(() => on ? d.priorities.add(code) : d.priorities.remove(code))
                    : null,
              ),
          ],
        ),
        const SizedBox(height: 12),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l.canRelocate),
          value: d.canRelocate,
          onChanged: (v) => setState(() => d.canRelocate = v),
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: d.bio,
          maxLength: 600,
          minLines: 3,
          maxLines: 6,
          decoration: InputDecoration(labelText: l.bio, alignLabelWithHint: true),
        ),
      ],
    );
  }
}
