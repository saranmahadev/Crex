import 'package:material_ui/material_ui.dart';

import '../../design/app_colors.dart';
import '../../design/widgets.dart';

/// Shown after asking for a reset link, whether or not the account exists.
class ResetSentScreen extends StatelessWidget {
  const ResetSentScreen({super.key, required this.email});

  final String email;

  @override
  Widget build(BuildContext context) => SheetScaffold(
    title: 'Check your email',
    subtitle: 'Reset your password in the browser.',
    footer: [
      FilledButton(
        // Closes this screen and Forgot password, leaving log in.
        onPressed: () => Navigator.of(context)
          ..pop()
          ..pop(),
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: AppColors.surface,
        ),
        child: const Text('Back to log in'),
      ),
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Send it again'),
      ),
    ],
    children: [
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppColors.successContainer,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Text(
          'If $email has an account, a reset link is on its way. Open it, '
          'choose a new password, then log in here.',
        ),
      ),
      const SizedBox(height: 16),
      const Text(
        'Nothing yet? Check your spam folder.',
        style: TextStyle(fontSize: 14, color: AppColors.muted),
      ),
    ],
  );
}
