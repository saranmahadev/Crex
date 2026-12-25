import 'package:material_ui/material_ui.dart';

import '../../design/app_colors.dart';
import '../../design/widgets.dart';
import '../auth_repository.dart';
import '../validators.dart';
import 'form_request.dart';
import 'new_password_screen.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, required this.auth});

  final AuthRepository auth;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen>
    with FormRequest {
  final _email = TextEditingController();
  String? _emailError;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  void _submit() {
    setState(() => _emailError = validateEmail(_email.text));
    if (_emailError != null) return;
    send(() async {
      final email = _email.text.trim();
      await widget.auth.sendResetCode(email);
      if (!mounted) return;
      // Not awaited: the button is free again if the user comes back.
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => NewPasswordScreen(auth: widget.auth, email: email),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) => SheetScaffold(
    title: 'Forgot password?',
    subtitle: 'We’ll email you a code.',
    footer: [SubmitButton(label: 'Send code', busy: busy, onPressed: _submit)],
    children: [
      ...notices,
      LabeledField(
        key: const Key('email'),
        label: 'Email',
        controller: _email,
        hint: 'you@example.com',
        error: _emailError,
        keyboard: TextInputType.emailAddress,
        autofill: AutofillHints.email,
        enabled: !busy,
        onSubmitted: _submit,
      ),
      const Text(
        'For your privacy, the next step looks the same whether or not an '
        'account exists.',
        style: TextStyle(fontSize: 14, color: AppColors.muted),
      ),
    ],
  );
}
