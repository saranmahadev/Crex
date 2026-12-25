/// Asks for the phone's fingerprint, face or PIN before showing the app.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../auth/auth_repository.dart';
import '../design/app_colors.dart';
import '../design/auction_ui.dart';
import '../platform/device.dart';
import '../platform/local_store.dart';

@immutable
class LockPrefs {
  const LockPrefs({
    this.on = false,
    this.afterMinutes = 1,
    this.stayOpenLive = true,
    this.hidePreview = false,
  });

  final bool on, stayOpenLive, hidePreview;
  final int afterMinutes;

  LockPrefs copyWith({
    bool? on,
    int? afterMinutes,
    bool? stayOpenLive,
    bool? hidePreview,
  }) => LockPrefs(
    on: on ?? this.on,
    afterMinutes: afterMinutes ?? this.afterMinutes,
    stayOpenLive: stayOpenLive ?? this.stayOpenLive,
    hidePreview: hidePreview ?? this.hidePreview,
  );

  String encode() =>
      '${on ? 1 : 0},$afterMinutes,${stayOpenLive ? 1 : 0},${hidePreview ? 1 : 0}';

  static LockPrefs decode(String? saved) {
    final parts = saved?.split(',') ?? const [];
    if (parts.length != 4) return const LockPrefs();
    return LockPrefs(
      on: parts[0] == '1',
      afterMinutes: int.tryParse(parts[1]) ?? 1,
      stayOpenLive: parts[2] == '1',
      hidePreview: parts[3] == '1',
    );
  }
}

class AppLock extends ChangeNotifier {
  AppLock({DateTime Function()? clock}) : _now = clock ?? DateTime.now;

  /// Replaced in tests.
  static AppLock instance = AppLock();

  static const _key = 'lock_prefs';
  final DateTime Function() _now;

  LockPrefs prefs = const LockPrefs();
  bool locked = false;

  /// Set while an auction on screen is running.
  bool inLiveAuction = false;
  DateTime? _left;

  /// [signedIn] is whether someone was already signed in as the app started.
  Future<void> start({required bool signedIn}) async {
    prefs = LockPrefs.decode(await LocalStore.instance.read(_key));
    locked = prefs.on && signedIn;
    if (prefs.hidePreview) unawaited(Device.instance.hidePreview(true));
    notifyListeners();
  }

  Future<void> update(LockPrefs next) async {
    if (next.hidePreview != prefs.hidePreview) {
      unawaited(Device.instance.hidePreview(next.hidePreview));
    }
    prefs = next;
    notifyListeners();
    await LocalStore.instance.write(_key, next.encode());
  }

  void left() => _left ??= _now();

  void returned() {
    final since = _left;
    _left = null;
    if (since == null || !prefs.on || locked) return;
    if (prefs.stayOpenLive && inLiveAuction) return;
    if (_now().difference(since) >= Duration(minutes: prefs.afterMinutes)) {
      locked = true;
      notifyListeners();
    }
  }

  Future<bool> unlock() async {
    final ok = await Device.instance.unlock();
    if (ok) {
      locked = false;
      _left = null;
      notifyListeners();
    }
    return ok;
  }

  /// On signing out: the next person signs in with a password, unlocked.
  Future<void> reset() async {
    locked = false;
    inLiveAuction = false;
    await update(const LockPrefs());
  }
}

/// Covers the whole app, above every screen, while it is locked.
class LockGate extends StatefulWidget {
  const LockGate({super.key, required this.auth, required this.child});

  final AuthRepository auth;
  final Widget child;

  @override
  State<LockGate> createState() => _LockGateState();
}

class _LockGateState extends State<LockGate> with WidgetsBindingObserver {
  late final AppLock _lock = AppLock.instance;
  late final bool _signedInAtStart = widget.auth.currentUser != null;

  /// Until the settings are read, a signed-in app shows nothing.
  late bool _loading = _signedInAtStart;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(
      _lock.start(signedIn: _signedInAtStart).whenComplete(() {
        if (mounted) setState(() => _loading = false);
      }),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _lock.left();
    if (state == AppLifecycleState.resumed) _lock.returned();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _lock,
    builder: (context, _) {
      final covered = _loading || _lock.locked;
      return Stack(
        children: [
          ExcludeSemantics(
            excluding: covered,
            child: ExcludeFocus(excluding: covered, child: widget.child),
          ),
          if (_loading)
            const Positioned.fill(child: ColoredBox(color: AppColors.primary))
          else if (_lock.locked)
            Positioned.fill(child: LockedScreen(auth: widget.auth)),
        ],
      );
    },
  );
}

class LockedScreen extends StatefulWidget {
  const LockedScreen({super.key, required this.auth});

  final AuthRepository auth;

  @override
  State<LockedScreen> createState() => _LockedScreenState();
}

class _LockedScreenState extends State<LockedScreen> {
  bool _failed = false;
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
  }

  Future<void> _unlock() async {
    if (_asking || !mounted) return;
    _asking = true;
    final ok = await AppLock.instance.unlock();
    _asking = false;
    if (mounted && !ok) setState(() => _failed = true);
  }

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.primary,
    child: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Spacer(),
            const Center(child: CpSymbol(size: 84, color: AppColors.accent)),
            const SizedBox(height: 16),
            Text(
              'Crex is locked',
              textAlign: TextAlign.center,
              style: display(26, AppColors.surface),
            ),
            const SizedBox(height: 8),
            Text(
              _failed
                  ? 'That did not work. Try again, or log out and sign in with your password.'
                  : 'Unlock to carry on',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.onDarkMuted),
            ),
            const Spacer(),
            ActionButton(_failed ? 'Try again' : 'Unlock', onPressed: _unlock),
            const SizedBox(height: 8),
            TextButton(
              onPressed: widget.auth.signOut,
              child: const Text(
                'Log out and use password',
                style: TextStyle(color: AppColors.surface),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class AppLockScreen extends StatefulWidget {
  const AppLockScreen({super.key});

  @override
  State<AppLockScreen> createState() => _AppLockScreenState();
}

class _AppLockScreenState extends State<AppLockScreen>
    with WidgetsBindingObserver {
  bool? _canLock;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // They may have just set a screen lock in the phone's settings.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final can = await Device.instance.canLock();
    if (mounted) setState(() => _canLock = can);
  }

  Future<void> _toggle(bool on) async {
    final lock = AppLock.instance;
    // Unlocking once first shows that the person can get back in.
    if (on && !await Device.instance.unlock()) return;
    await lock.update(lock.prefs.copyWith(on: on));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: AppLock.instance,
    builder: (context, _) {
      final lock = AppLock.instance;
      final prefs = lock.prefs;
      return AppPage(
        title: 'App lock',
        subtitle: 'Uses your phone’s fingerprint, face or PIN',
        footer: [
          if (_canLock == false)
            ActionButton(
              'Open phone settings',
              onPressed: Device.instance.openSecuritySettings,
            ),
        ],
        children: [
          ListCard([
            SwitchListTile(
              title: const Text('Lock Crex'),
              value: prefs.on,
              onChanged: _canLock ?? false ? _toggle : null,
            ),
          ]),
          if (_canLock == false)
            const Callout(
              'No screen lock',
              'Set a PIN, pattern or fingerprint in the phone settings, then come back.',
            ),
          if (prefs.on) ...[
            const Heading('Lock after leaving the app'),
            Segments<int>(
              options: const {0: 'Immediately', 1: '1 minute', 5: '5 minutes'},
              value: prefs.afterMinutes,
              onChanged: (v) => lock.update(prefs.copyWith(afterMinutes: v)),
            ),
            ListCard([
              SwitchListTile(
                title: const Text('Stay open during a live auction'),
                subtitle: const Text('So a bid is never held up'),
                value: prefs.stayOpenLive,
                onChanged: (v) => lock.update(prefs.copyWith(stayOpenLive: v)),
              ),
              SwitchListTile(
                title: const Text('Hide app preview'),
                subtitle: const Text('Also blocks screenshots'),
                value: prefs.hidePreview,
                onChanged: (v) => lock.update(prefs.copyWith(hidePreview: v)),
              ),
            ]),
          ],
          const Text('Crex never sees your fingerprint or face.', style: muted),
        ],
      );
    },
  );
}
