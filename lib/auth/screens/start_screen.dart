import 'package:material_ui/material_ui.dart';

import '../../design/app_colors.dart';
import '../../design/app_theme.dart';
import '../../design/brand.dart';
import '../auth_repository.dart';
import 'log_in_screen.dart';
import 'sign_up_screen.dart';

/// The first page a signed-out user sees.
class StartScreen extends StatelessWidget {
  const StartScreen({super.key, required this.auth});

  final AuthRepository auth;

  void _open(BuildContext context, Widget screen) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => screen));

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.primary,
    body: Stack(
      children: [
        const Positioned.fill(child: CustomPaint(painter: _PitchPainter())),
        SafeArea(
          child: CustomScrollView(
            slivers: [
              SliverFillRemaining(
                hasScrollBody: false,
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: BrandLockup(),
                      ),
                      const Expanded(
                        child: Padding(
                          padding: EdgeInsets.symmetric(vertical: 24),
                          child: Center(child: _SoldTicket()),
                        ),
                      ),
                      const Text.rich(
                        TextSpan(
                          text: 'Your auction.\n',
                          children: [
                            TextSpan(
                              text: 'Your squad night.',
                              style: TextStyle(color: AppColors.accent),
                            ),
                          ],
                        ),
                        style: TextStyle(
                          fontFamily: AppFonts.display,
                          fontSize: 38,
                          height: 1.1,
                          fontWeight: FontWeight.w700,
                          color: AppColors.surface,
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Open a room, share the code and bid on players '
                        'live with your friends.',
                        style: TextStyle(color: AppColors.onDarkMuted),
                      ),
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: () =>
                            _open(context, SignUpScreen(auth: auth)),
                        child: const Text('Get started'),
                      ),
                      const SizedBox(height: 14),
                      OutlinedButton(
                        onPressed: () =>
                            _open(context, LogInScreen(auth: auth)),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.surface,
                          side: const BorderSide(
                            color: AppColors.outlineOnDark,
                            width: 1.5,
                          ),
                        ),
                        child: const Text('I already have an account'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// An example sale, to show what the app is for.
class _SoldTicket extends StatelessWidget {
  const _SoldTicket();

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Transform.rotate(
      angle: -.07,
      child: Container(
        width: 250,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(24),
          boxShadow: const [
            BoxShadow(
              color: Color(0x59000000),
              blurRadius: 48,
              offset: Offset(0, 24),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  decoration: const ShapeDecoration(
                    color: AppColors.accent,
                    shape: StadiumBorder(),
                  ),
                  child: const Text(
                    'SOLD',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
                const Text(
                  'Sample',
                  style: TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ],
            ),
            const Text(
              'Vikram Sethi',
              style: TextStyle(
                fontFamily: AppFonts.display,
                fontSize: 22,
                fontWeight: FontWeight.w700,
              ),
            ),
            const Text(
              'All-rounder',
              style: TextStyle(fontSize: 13, color: AppColors.muted),
            ),
            const Text(
              '₹11,000',
              style: TextStyle(
                fontFamily: AppFonts.display,
                fontSize: 44,
                height: 1.1,
                fontWeight: FontWeight.w700,
              ),
            ),
            const Divider(color: AppColors.outline),
            const Text('to Karan Mehta', style: TextStyle(fontSize: 13)),
          ],
        ),
      ),
    ),
  );
}

class _PitchPainter extends CustomPainter {
  const _PitchPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = AppColors.pitch
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final centre = Offset(size.width / 2, size.height * .28);
    canvas
      ..drawCircle(centre, size.width * .77, line)
      ..drawCircle(centre, size.width * .49, line)
      ..drawRect(Rect.fromCenter(center: centre, width: 76, height: 220), line);
  }

  @override
  bool shouldRepaint(_PitchPainter oldDelegate) => false;
}
