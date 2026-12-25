import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../design/widgets.dart';
import '../auth_repository.dart';
import '../validators.dart';
import 'check_email_screen.dart';
import 'form_request.dart';
import 'log_in_screen.dart';

class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key, required this.auth});

  final AuthRepository auth;

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> with FormRequest {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  String? _nameError, _emailError, _passwordError;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _submit() {
    setState(() {
      _nameError = validateName(_name.text);
      _emailError = validateEmail(_email.text);
      _passwordError = validateNewPassword(_password.text);
    });
    if ((_nameError ?? _emailError ?? _passwordError) != null) return;
    send(() async {
      final email = _email.text.trim();
      final result = await widget.auth.signUp(
        name: _name.text.trim(),
        email: email,
        password: _password.text,
      );
      TextInput.finishAutofillContext();
      if (result == SignUpResult.confirmEmail && mounted) {
        await Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => CheckEmailScreen(auth: widget.auth, email: email),
          ),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) => AutofillGroup(
    child: SheetScaffold(
      title: 'Create account',
      subtitle: 'One account to host and to bid.',
      footer: [
        SubmitButton(label: 'Create account', busy: busy, onPressed: _submit),
        TextButton(
          onPressed: () => Navigator.of(context).pushReplacement(
            MaterialPageRoute<void>(
              builder: (_) => LogInScreen(auth: widget.auth),
            ),
          ),
          child: const Text('Already registered? Log in'),
        ),
      ],
      children: [
        ...notices,
        LabeledField(
          key: const Key('name'),
          label: 'Full name',
          controller: _name,
          hint: 'Your name',
          error: _nameError,
          keyboard: TextInputType.name,
          autofill: AutofillHints.name,
          enabled: !busy,
        ),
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
          hint: 'Choose a password',
          helper: '8 or more characters, with a letter and a number.',
          error: _passwordError,
          obscure: true,
          autofill: AutofillHints.newPassword,
          enabled: !busy,
          onSubmitted: _submit,
        ),
      ],
    ),
  );
}
