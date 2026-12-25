import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:material_ui/material_ui.dart';

import '../core/providers.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/profile_form.dart';

class LanguageButton extends ConsumerWidget {
  const LanguageButton({super.key, this.color});
  final Color? color;

  @override
  Widget build(BuildContext context, WidgetRef ref) => TextButton(
    style: TextButton.styleFrom(foregroundColor: color, minimumSize: const Size(48, 48)),
    onPressed: () => ref.read(localeProvider.notifier).set(context.isArabic ? 'fr' : 'ar'),
    // Chaque langue est écrite dans sa propre écriture.
    child: Text(context.isArabic ? 'Français' : 'العربية'),
  );
}

class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    return Scaffold(
      backgroundColor: Palette.blue,
      body: Stack(
        children: [
          const Positioned.fill(child: CustomPaint(painter: _ZelligePainter())),
          SafeArea(
            // La carte reste en bas quand il y a de la place et défile sinon (petit écran, grand texte).
            child: CustomScrollView(
              slivers: [
                const SliverToBoxAdapter(
                  child: Align(
                    alignment: AlignmentDirectional.topEnd,
                    child: LanguageButton(color: Colors.white),
                  ),
                ),
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        margin: const EdgeInsets.all(16),
                        padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(28)),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text('DarNiya', style: context.text.titleLarge!.copyWith(color: Palette.blue)),
                            const SizedBox(height: 8),
                            Text(l.tagline, style: context.text.displaySmall),
                            const SizedBox(height: 12),
                            Text(
                              l.taglineBody,
                              style: context.text.bodyLarge!.copyWith(color: Palette.slate, height: 1.5),
                            ),
                            const SizedBox(height: 24),
                            if (isDemo) ...[
                              ActionButton(
                                label: l.tryDemo,
                                onPressed: () => ref.read(sessionProvider.notifier).login('', ''),
                              ),
                              const SizedBox(height: 8),
                              OutlinedButton(onPressed: () => context.push('/register'), child: Text(l.createAccount)),
                              const SizedBox(height: 12),
                              Text(
                                l.demoNotice,
                                textAlign: TextAlign.center,
                                style: context.text.bodySmall!.copyWith(color: Palette.slate),
                              ),
                            ] else ...[
                              FilledButton(onPressed: () => context.push('/register'), child: Text(l.createAccount)),
                              const SizedBox(height: 8),
                              OutlinedButton(onPressed: () => context.push('/login'), child: Text(l.login)),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Étoiles en quinconce, avec quelques-unes en safran.
class _ZelligePainter extends CustomPainter {
  const _ZelligePainter();

  @override
  void paint(Canvas canvas, Size size) {
    const cell = 92.0;
    for (var row = 0; row * cell < size.height + cell; row++) {
      for (var col = 0; col * cell < size.width + cell; col++) {
        final accent = (row * 3 + col * 5) % 11 == 4;
        canvas.save();
        canvas.translate(col * cell - cell / 2, row * cell - cell / 2);
        StarPainter(color: accent ? Palette.saffron : const Color(0xFF3B4BB3)).paint(canvas, const Size.square(cell));
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_ZelligePainter old) => false;
}

class CredentialFields extends StatefulWidget {
  const CredentialFields({super.key, required this.email, required this.password, this.isNew = false});
  final TextEditingController email, password;
  final bool isNew;

  @override
  State<CredentialFields> createState() => _CredentialFieldsState();
}

class _CredentialFieldsState extends State<CredentialFields> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return AutofillGroup(
      child: Column(
        children: [
          TextFormField(
            controller: widget.email,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.email],
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(labelText: l.email),
            validator: (v) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]{2,}$').hasMatch(v!.trim()) ? null : l.errorEmailInvalid,
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: widget.password,
            obscureText: _hidden,
            autocorrect: false,
            enableSuggestions: false,
            autofillHints: [widget.isNew ? AutofillHints.newPassword : AutofillHints.password],
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(
              labelText: l.password,
              helperText: widget.isNew ? l.passwordHelp : null,
              suffixIcon: IconButton(
                tooltip: l.showPassword,
                icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                onPressed: () => setState(() => _hidden = !_hidden),
              ),
            ),
            validator: (v) =>
                widget.isNew && (v!.length < 10 || v.length > 128) ? l.errorPasswordLength : requiredField(context)(v),
          ),
        ],
      ),
    );
  }
}

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});
  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController(), _password = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.l10n.login), actions: const [LanguageButton()]),
    body: Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          CredentialFields(email: _email, password: _password),
          const SizedBox(height: 24),
          ActionButton(
            label: context.l10n.login,
            onPressed: () async {
              if (_form.currentState!.validate()) {
                await ref.read(sessionProvider.notifier).login(_email.text.trim(), _password.text);
              }
            },
          ),
        ],
      ),
    ),
  );
}

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});
  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _forms = List.generate(3, (_) => GlobalKey<FormState>());
  final _email = TextEditingController(), _password = TextEditingController(), _birth = TextEditingController();
  final _draft = ProfileDraft();
  int _step = 0;
  bool _consent = false;

  @override
  void dispose() {
    for (final c in [_email, _password, _birth]) {
      c.dispose();
    }
    _draft.dispose();
    super.dispose();
  }

  Future<void> _pickBirthDate() async {
    final now = DateTime.now();
    final adult = DateTime(now.year - 18, now.month, now.day);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final date = await showDatePicker(
      context: context,
      initialDate: _draft.birthDate ?? DateTime(now.year - 28),
      firstDate: DateTime(now.year - 100),
      lastDate: adult,
      initialDatePickerMode: DatePickerMode.year,
    );
    if (date == null) return;
    _draft.birthDate = date;
    _birth.text = DateFormat.yMMMMd(locale).format(date);
  }

  Future<void> _next() async {
    if (!_forms[_step].currentState!.validate()) return;
    if (_step < 2) return setState(() => _step++);
    if (!_consent) return context.snack(context.l10n.consentRequired);
    await ref.read(sessionProvider.notifier).register(_email.text.trim(), _password.text, _draft.build());
  }

  void _back() => _step == 0 ? context.pop() : setState(() => _step--);

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final titles = [l.stepAccount, l.stepIdentity, l.stepProject];
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) => didPop ? null : _back(),
      child: Scaffold(
        appBar: AppBar(
          leading: BackButton(onPressed: _back),
          actions: const [LanguageButton()],
        ),
        body: Form(
          key: _forms[_step],
          child: ListView(
            key: ValueKey(_step),
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
            children: [
              Text(l.stepOf(_step + 1), style: context.text.labelLarge!.copyWith(color: Palette.blue)),
              const SizedBox(height: 4),
              Text(titles[_step], style: context.text.headlineMedium),
              const SizedBox(height: 24),
              if (_step == 0) CredentialFields(email: _email, password: _password, isNew: true),
              if (_step == 1) ...[
                FormField<String>(
                  initialValue: _draft.gender,
                  validator: (v) => v == null ? l.required : null,
                  builder: (field) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l.iAm, style: context.text.titleMedium),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final (code, name) in [('female', l.female), ('male', l.male)])
                            ChoiceChip(
                              label: Text(name),
                              selected: field.value == code,
                              onSelected: (_) => field.didChange(_draft.gender = code),
                            ),
                        ],
                      ),
                      if (field.hasError)
                        Text(field.errorText!, style: context.text.bodySmall!.copyWith(color: Palette.danger)),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _birth,
                  readOnly: true,
                  onTap: _pickBirthDate,
                  decoration: InputDecoration(
                    labelText: l.birthDate,
                    helperText: l.birthDateHelp,
                    suffixIcon: const Icon(Icons.calendar_today_outlined),
                  ),
                  validator: requiredField(context),
                ),
                const SizedBox(height: 16),
                IdentityFields(_draft),
              ],
              if (_step == 2) ...[
                ProjectFields(_draft),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(l.consent, style: context.text.bodyMedium),
                  value: _consent,
                  onChanged: (v) => setState(() => _consent = v!),
                ),
              ],
              const SizedBox(height: 24),
              ActionButton(label: _step < 2 ? l.continueLabel : l.createAccount, onPressed: _next),
            ],
          ),
        ),
      ),
    );
  }
}
