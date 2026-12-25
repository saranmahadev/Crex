import 'package:material_ui/material_ui.dart';

import '../design/app_colors.dart';
import '../design/app_theme.dart';
import '../design/brand.dart';
import 'app.dart';
import 'services.dart';

/// Shows the loading page while the saved session is restored.
class Startup extends StatefulWidget {
  const Startup({super.key, required this.connect});

  final Future<Services> Function() connect;

  @override
  State<Startup> createState() => _StartupState();
}

class _StartupState extends State<Startup> {
  late final Future<Services> _services = widget.connect();

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _services,
    builder: (context, snapshot) {
      if (snapshot.data case final services?) {
        return CrexApp(auth: services.auth, auctions: services.auctions);
      }
      return MaterialApp(
        theme: AppTheme.light,
        debugShowCheckedModeBanner: false,
        home: _Loading(failed: snapshot.hasError),
      );
    },
  );
}

class _Loading extends StatelessWidget {
  const _Loading({required this.failed});

  final bool failed;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.primary,
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 20,
          children: [
            const BrandMark(size: 96),
            Text(
              failed
                  ? 'Crex could not start. Close the app and open it again.'
                  : 'Restoring your session…',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.onDarkMuted),
            ),
          ],
        ),
      ),
    ),
  );
}
