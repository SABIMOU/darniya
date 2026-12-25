import 'dart:math';

import 'package:intl/intl.dart' show Bidi;
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../data/models.dart';
import '../l10n/app_localizations.dart';

extension ContextText on BuildContext {
  L10n get l10n => L10n.of(this);
  TextTheme get text => Theme.of(this).textTheme;
  bool get isArabic => Localizations.localeOf(this).languageCode == 'ar';

  void snack(String message) => ScaffoldMessenger.of(this)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Traduction des codes de l'API. Un code inconnu ne fait jamais planter l'écran.
extension Labels on L10n {
  String error(Object e) => switch (e is ApiError ? e.code : '') {
    'network' => errorNetwork,
    'bad_credentials' => errorBadCredentials,
    'email_taken' => errorEmailTaken,
    'email_invalid' => errorEmailInvalid,
    'password_length' => errorPasswordLength,
    'underage' => errorUnderage,
    'too_many_attempts' => errorTooManyAttempts,
    'not_found' => errorNotFound,
    _ => errorGeneric,
  };
  String horizonName(String c) => switch (c) {
    'six_months' => horizonSixMonths,
    'one_year' => horizonOneYear,
    'two_years' => horizonTwoYears,
    _ => c,
  };
  String childrenName(String c) => switch (c) {
    'yes' => childrenYes,
    'no' => childrenNo,
    'open' => childrenOpen,
    _ => c,
  };
  String maritalName(String c) => switch (c) {
    'single' => maritalSingle,
    'divorced' => maritalDivorced,
    'widowed' => maritalWidowed,
    _ => c,
  };
  String priorityName(String c) => switch (c) {
    'family' => priorityFamily,
    'education' => priorityEducation,
    'stability' => priorityStability,
    'generosity' => priorityGenerosity,
    'communication' => priorityCommunication,
    'ambition' => priorityAmbition,
    'simplicity' => prioritySimplicity,
    'travel' => priorityTravel,
    _ => c,
  };
  String reasonName(String c) => switch (c) {
    'same_horizon' => reasonSameHorizon,
    'same_children' => reasonSameChildren,
    'children_open' => reasonChildrenOpen,
    'shared_priorities' => reasonSharedPriorities,
    'same_city' => reasonSameCity,
    'can_relocate' => reasonCanRelocate,
    'close_age' => reasonCloseAge,
    _ => c,
  };
  String statusName(String c) => switch (c) {
    'accepted' => statusAccepted,
    'declined' => statusDeclined,
    _ => statusPending,
  };
  String reportName(String c) => switch (c) {
    'fake' => reportFake,
    'disrespect' => reportDisrespect,
    'money' => reportMoney,
    _ => reportOther,
  };
}

/// Étoile à huit branches des zelliges. Chaque branche peut être allumée séparément.
class StarPainter extends CustomPainter {
  const StarPainter({required this.color, this.lit = 0, this.litColor = Palette.saffron});
  final Color color, litColor;
  final int lit;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final outer = size.shortestSide / 2;
    // Rayon du creux de l'étoile formée par deux carrés tournés de 45 degrés.
    final inner = outer * cos(pi / 4) / cos(pi / 8);
    Offset at(double radius, double angle) => center + Offset(sin(angle), -cos(angle)) * radius;
    for (var i = 0; i < 8; i++) {
      final angle = i * pi / 4;
      final branch = Path()
        ..moveTo(center.dx, center.dy)
        ..lineTo(at(inner, angle - pi / 8).dx, at(inner, angle - pi / 8).dy)
        ..lineTo(at(outer, angle).dx, at(outer, angle).dy)
        ..lineTo(at(inner, angle + pi / 8).dx, at(inner, angle + pi / 8).dy)
        ..close();
      final paint = Paint()..color = i < lit ? litColor : color;
      canvas.drawPath(branch, paint);
      // Un trait de la même couleur ferme le joint entre deux branches voisines.
      canvas.drawPath(
        branch,
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.6,
      );
    }
  }

  @override
  bool shouldRepaint(StarPainter old) => old.color != color || old.lit != lit || old.litColor != litColor;
}

/// Initiale dans une étoile. Aucune photo n'est demandée dans cette version.
class StarAvatar extends StatelessWidget {
  const StarAvatar(this.name, {super.key, this.size = 56});
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: const StarPainter(color: Palette.blue),
        child: Center(
          child: Text(
            name.isEmpty ? '' : name.characters.first.toUpperCase(),
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              fontFamily: 'ElMessiri',
              fontWeight: FontWeight.w700,
              fontSize: size * .38,
              height: 1,
              color: Colors.white,
            ),
          ),
        ),
      ),
    ),
  );
}

/// Score sur 100, montré par le nombre de branches allumées.
class ScoreStar extends StatelessWidget {
  const ScoreStar(this.score, {super.key, this.size = 56});
  final int score;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: context.l10n.scoreOf(score),
    excludeSemantics: true,
    child: SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: StarPainter(color: const Color(0xFFE4E7F4), lit: (score * 8 / 100).round()),
        child: Center(
          child: Container(
            width: size * .52,
            height: size * .52,
            alignment: Alignment.center,
            decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
            child: Text(
              '$score',
              textScaler: TextScaler.noScaling,
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: size * .25, height: 1, color: Palette.night),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Texte écrit par une personne. Son sens de lecture suit sa langue, pas celle de l'interface :
/// une présentation en français garde sa ponctuation à droite même quand l'application est en arabe.
class UserText extends StatelessWidget {
  const UserText(this.data, {super.key, this.style, this.maxLines});
  final String data;
  final TextStyle? style;
  final int? maxLines;

  @override
  Widget build(BuildContext context) => Text(
    data,
    style: style,
    maxLines: maxLines,
    overflow: maxLines == null ? null : TextOverflow.ellipsis,
    textDirection: Bidi.detectRtlDirectionality(data) ? TextDirection.rtl : TextDirection.ltr,
    // L'alignement reste celui de l'interface.
    textAlign: context.isArabic ? TextAlign.right : TextAlign.left,
  );
}

class Tag extends StatelessWidget {
  const Tag(this.label, {super.key, this.color = const Color(0xFFE9ECF9), this.textColor = Palette.night});
  const Tag.fictional(this.label, {super.key}) : color = const Color(0xFFFFF0CF), textColor = const Color(0xFF6B4700);
  final String label;
  final Color color, textColor;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(8)),
    child: Text(label, style: context.text.labelMedium!.copyWith(color: textColor)),
  );
}

/// État vide ou erreur : ce qui se passe, puis quoi faire.
class Notice extends StatelessWidget {
  const Notice(this.message, {super.key, this.hint, this.action, this.onAction});
  final String message;
  final String? hint, action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox.square(
            dimension: 56,
            child: CustomPaint(painter: StarPainter(color: Color(0xFFD3D9F0))),
          ),
          const SizedBox(height: 20),
          Text(message, textAlign: TextAlign.center, style: context.text.titleMedium),
          if (hint != null) ...[
            const SizedBox(height: 8),
            Text(
              hint!,
              textAlign: TextAlign.center,
              style: context.text.bodyMedium!.copyWith(color: Palette.slate),
            ),
          ],
          if (action != null) ...[const SizedBox(height: 20), FilledButton(onPressed: onAction, child: Text(action!))],
        ],
      ),
    ),
  );
}

/// Bouton qui se désactive pendant l'opération et affiche l'erreur éventuelle.
class ActionButton extends StatefulWidget {
  const ActionButton({super.key, required this.label, required this.onPressed, this.outlined = false});
  final String label;
  final Future<void> Function() onPressed;
  final bool outlined;

  @override
  State<ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<ActionButton> {
  bool _busy = false;

  Future<void> _run() async {
    setState(() => _busy = true);
    try {
      await widget.onPressed();
    } on ApiError catch (e) {
      if (mounted) context.snack(context.l10n.error(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final child = _busy
        ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
        : Text(widget.label);
    final onPressed = _busy ? null : _run;
    return widget.outlined
        ? OutlinedButton(onPressed: onPressed, child: child)
        : FilledButton(onPressed: onPressed, child: child);
  }
}
