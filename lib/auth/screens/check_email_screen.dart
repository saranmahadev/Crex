import 'package:material_ui/material_ui.dart';

import '../../design/app_colors.dart';
import '../../design/widgets.dart';
import '../auth_repository.dart';
import 'log_in_screen.dart';

class CheckEmailScreen extends StatelessWidget {
  const CheckEmailScreen({super.key, required this.auth, required this.email});

  final AuthRepository auth;
  final String email;

  @override
  Widget build(BuildContext context) => SheetScaffold(
    title: 'Check your email',
    subtitle: 'One more step.',
    footer: [
      FilledButton(
        onPressed: () => Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(builder: (_) => LogInScreen(auth: auth)),
        ),
        child: const Text('Back to log in'),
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
          'We sent a confirmation link to $email. Open it, then log in.',
        ),
      ),
    ],
  );
}
