final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

String? validateName(String value) {
  final name = value.trim();
  if (name.isEmpty) return 'Enter your name.';
  return name.length > 80 ? 'Use 80 characters or fewer.' : null;
}

String? validateEmail(String value) =>
    _email.hasMatch(value.trim()) ? null : 'Enter a valid email address.';

String? validateNewPassword(String value) =>
    value.length >= 8 &&
        value.contains(RegExp('[A-Za-z]')) &&
        value.contains(RegExp('[0-9]'))
    ? null
    : 'This password is too weak.';

String? validateCode(String value) =>
    RegExp(r'^[0-9]{6,10}$').hasMatch(value.trim())
    ? null
    : 'Enter the code from the email.';
