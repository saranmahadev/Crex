import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../design/widgets.dart';
import '../auth_repository.dart';
import '../validators.dart';
import 'form_request.dart';

class NewPasswordScreen extends StatefulWidget {
  const NewPasswordScreen({super.key, required this.auth, required this.email});

  final AuthRepository auth;
  final String email;

  @override
  State<NewPasswordScreen> createState() => _NewPasswordScreenState();
}

class _NewPasswordScreenState extends State<NewPasswordScreen>
    with FormRequest {
  final _code = TextEditingController();
  final _password = TextEditingController();
  String? _codeError, _passwordError;

  @override
  void dispose() {
    // Does nothing once the reset has finished.
    unawaited(widget.auth.cancelReset());
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  void _submit() {
    setState(() {
      _codeError = validateCode(_code.text);
      _passwordError = validateNewPassword(_password.text);
    });
    if ((_codeError ?? _passwordError) != null) return;
    send(
      () => widget.auth.resetPassword(
        email: widget.email,
        code: _code.text.trim(),
        newPassword: _password.text,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    // Leaving mid-request could sign in before the password is saved.
    canPop: !busy,
    child: _form(context),
  );

  Widget _form(BuildContext context) => SheetScaffold(
    title: 'New password',
    subtitle: 'If the email has an account, a code is on its way.',
    footer: [
      SubmitButton(label: 'Save and log in', busy: busy, onPressed: _submit),
      TextButton(
        onPressed: busy ? null : () => Navigator.of(context).pop(),
        child: const Text('Send a new code'),
      ),
    ],
    children: [
      ...notices,
      LabeledField(
        key: const Key('code'),
        label: 'Code from the email',
        controller: _code,
        hint: 'Numbers only',
        error: _codeError,
        keyboard: TextInputType.number,
        autofill: AutofillHints.oneTimeCode,
        enabled: !busy,
      ),
      LabeledField(
        key: const Key('password'),
        label: 'New password',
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
  );
}
