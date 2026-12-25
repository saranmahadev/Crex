import 'package:material_ui/material_ui.dart';

import '../auth/auth_repository.dart';
import '../design/app_colors.dart';
import '../design/app_theme.dart';

/// Signed-in home. Rooms arrive in the next phase.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.auth, required this.user});

  final AuthRepository auth;
  final AuthUser user;

  String get _initials => user.name
      .split(RegExp(r'\s+'))
      .where((word) => word.isNotEmpty)
      .take(2)
      .map((word) => word.characters.first)
      .join()
      .toUpperCase();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        _header(context),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: const [
              _ComingNext(
                'Create an auction',
                'Run your own room as the auctioneer.',
              ),
              _ComingNext('Join with a code', 'Bid in a friend’s room.'),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: OutlinedButton(
              onPressed: auth.signOut,
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.error,
                backgroundColor: AppColors.surface,
              ),
              child: const Text('Log out'),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _header(BuildContext context) => Container(
    padding: EdgeInsets.fromLTRB(
      24,
      24 + MediaQuery.paddingOf(context).top,
      24,
      24,
    ),
    decoration: const BoxDecoration(
      color: AppColors.primary,
      borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
    ),
    child: Row(
      spacing: 14,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Welcome',
                style: TextStyle(color: AppColors.onDarkMuted),
              ),
              Text(
                user.name,
                style: const TextStyle(
                  fontFamily: AppFonts.display,
                  fontSize: 30,
                  fontWeight: FontWeight.w700,
                  color: AppColors.surface,
                ),
              ),
              Text(
                user.email,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.onDarkMuted,
                ),
              ),
            ],
          ),
        ),
        ExcludeSemantics(
          child: Container(
            width: 52,
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.accent,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Text(
              _initials,
              style: const TextStyle(
                fontFamily: AppFonts.display,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _ComingNext extends StatelessWidget {
  const _ComingNext(this.title, this.description);

  final String title;
  final String description;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: AppColors.surface,
      border: Border.all(color: AppColors.outline, width: 1.5),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        Row(
          spacing: 8,
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontFamily: AppFonts.display,
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: const ShapeDecoration(
                color: AppColors.background,
                shape: StadiumBorder(),
              ),
              child: const Text(
                'Coming next',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.muted,
                ),
              ),
            ),
          ],
        ),
        Text(description, style: const TextStyle(color: AppColors.muted)),
      ],
    ),
  );
}
