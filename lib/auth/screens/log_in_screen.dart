import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../design/widgets.dart';
import '../auth_repository.dart';
import '../validators.dart';
import 'forgot_password_screen.dart';
import 'form_request.dart';
import 'sign_up_screen.dart';

class LogInScreen extends StatefulWidget {
  const LogInScreen({super.key, required this.auth});

  final AuthRepository auth;

  @override
  State<LogInScreen> createState() => _LogInScreenState();
}

class _LogInScreenState extends State<LogInScreen> with FormRequest {
  final _email = TextEditingController();
  final _password = TextEditingController();
  String? _emailError, _passwordError;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _submit() {
    setState(() {
      _emailError = validateEmail(_email.text);
      _passwordError = _password.text.isEmpty ? 'Enter your password.' : null;
    });
    if ((_emailError ?? _passwordError) != null) return;
    send(() async {
      await widget.auth.signIn(
        email: _email.text.trim(),
        password: _password.text,
      );
      TextInput.finishAutofillContext();
    });
  }

  @override
  Widget build(BuildContext context) => AutofillGroup(
    child: SheetScaffold(
      title: 'Welcome back',
      subtitle: 'Log in to your auction rooms.',
      footer: [
        SubmitButton(label: 'Log in', busy: busy, onPressed: _submit),
        TextButton(
          onPressed: () => Navigator.of(context).pushReplacement(
            MaterialPageRoute<void>(
              builder: (_) => SignUpScreen(auth: widget.auth),
            ),
          ),
          child: const Text('New here? Create an account'),
        ),
      ],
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
        ),
        LabeledField(
          key: const Key('password'),
          label: 'Password',
          controller: _password,
          hint: 'Your password',
          error: _passwordError,
          obscure: true,
          autofill: AutofillHints.password,
          enabled: !busy,
          onSubmitted: _submit,
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => ForgotPasswordScreen(auth: widget.auth),
              ),
            ),
            child: const Text('Forgot password?'),
          ),
        ),
      ],
    ),
  );
}
