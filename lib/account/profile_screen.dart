/// Your account and this phone's settings.
library;

import 'package:material_ui/material_ui.dart';

import '../alerts/alerts.dart';
import '../alerts/reminders.dart';
import '../auction/data/auction_repository.dart';
import '../auction/data/models.dart';
import '../auction/screens/common.dart';
import '../auth/auth_repository.dart';
import '../auth/screens/auth_messages.dart';
import '../auth/screens/form_request.dart';
import '../auth/validators.dart';
import '../design/app_colors.dart';
import '../design/auction_ui.dart';
import '../design/widgets.dart';
import '../feedback/cues.dart';
import '../platform/kind.dart';
import '../platform/local_store.dart';
import 'app_lock.dart';
import 'legal.dart';

const _chevron = Icon(Icons.chevron_right, color: AppColors.muted);

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.auth,
    required this.auctions,
    required this.rooms,
  });

  final AuthRepository auth;
  final AuctionRepository auctions;
  final List<RoomSummary> rooms;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  Future<void> _go(Widget screen) async {
    await push<void>(context, screen);
    if (mounted) setState(() {}); // The name may have changed.
  }

  Future<void> _everywhere() async {
    if (await confirm(
      context,
      'Log out on every phone?',
      'Every phone signed in to this account, including this one, will need the password again.',
      'Log out everywhere',
      danger: true,
    )) {
      await widget.auth.signOutEverywhere();
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.auth.currentUser;
    // Null for a moment while signing out.
    if (user == null) return const Scaffold();
    Widget row(String title, String? subtitle, VoidCallback onTap) => RowItem(
      title: title,
      subtitle: subtitle,
      trailing: _chevron,
      onTap: onTap,
    );
    return AppPage(
      title: 'Profile',
      footer: [
        ActionButton.plain('Log out', onPressed: widget.auth.signOut),
        Row(
          spacing: 8,
          children: [
            Expanded(
              child: ActionButton.plain('Log out all', onPressed: _everywhere),
            ),
            Expanded(
              child: ActionButton.danger(
                'Delete account',
                onPressed: () => _go(
                  DeleteAccountScreen(
                    auth: widget.auth,
                    auctions: widget.auctions,
                    rooms: widget.rooms,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
      children: [
        ListCard([
          RowItem(
            lead: Avatar(initialsOf(user.name), colour: AppColors.accent),
            title: user.name,
            subtitle: user.email,
          ),
        ]),
        ListCard([
          row(
            'Your name',
            user.name,
            () => _go(EditNameScreen(auth: widget.auth)),
          ),
          row(
            'Password',
            'Change it',
            () => _go(ChangePasswordScreen(auth: widget.auth)),
          ),
          row(
            'Sound and alerts',
            'Sound, vibration, reminders',
            () => _go(const SoundAlertsScreen()),
          ),
          row(
            'App lock',
            AppLock.instance.prefs.on ? 'On' : 'Off',
            () => _go(const AppLockScreen()),
          ),
        ]),
        ListCard([
          row(
            'Privacy policy',
            null,
            () => _go(const LegalScreen('Privacy policy', privacyPolicy)),
          ),
          row(
            'Terms of use',
            null,
            () => _go(const LegalScreen('Terms of use', termsOfUse)),
          ),
          const RowItem(title: 'Version', trailing: Text(appVersion)),
        ]),
      ],
    );
  }
}

class EditNameScreen extends StatefulWidget {
  const EditNameScreen({super.key, required this.auth});

  final AuthRepository auth;

  @override
  State<EditNameScreen> createState() => _EditNameScreenState();
}

class _EditNameScreenState extends State<EditNameScreen> with FormRequest {
  late final _name = TextEditingController(text: widget.auth.currentUser?.name);
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _error = validateName(_name.text));
    if (_error != null) return;
    await send(() async {
      await widget.auth.changeName(_name.text.trim());
      if (mounted) {
        toast(context, 'Name saved.');
        Navigator.pop(context);
      }
    });
  }

  @override
  Widget build(BuildContext context) => AppPage(
    title: 'Your name',
    footer: [ActionButton('Save name', onPressed: busy ? null : _save)],
    children: [
      ...notices,
      LabeledField(
        key: const Key('new_name'),
        label: 'Full name',
        controller: _name,
        error: _error,
      ),
      const Text(
        'Shown to others in auctions that have not finished.',
        style: muted,
      ),
    ],
  );
}

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key, required this.auth});

  final AuthRepository auth;

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen>
    with FormRequest {
  final _current = TextEditingController();
  final _new = TextEditingController();
  final _again = TextEditingController();
  String? _newError, _againError;

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    _again.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _newError = validateNewPassword(_new.text);
      _againError = _new.text == _again.text
          ? null
          : 'The passwords do not match.';
    });
    if (_newError != null || _againError != null) return;
    await send(() async {
      await widget.auth.changePassword(current: _current.text, next: _new.text);
      if (mounted) {
        toast(context, 'Password changed.');
        Navigator.pop(context);
      }
    });
  }

  @override
  Widget build(BuildContext context) => AppPage(
    title: 'Password',
    footer: [ActionButton('Change password', onPressed: busy ? null : _save)],
    children: [
      if (failure == AuthFailure.invalidCredentials)
        const Callout.bad('Not changed', 'That is not your current password.')
      else
        ...notices,
      LabeledField(
        key: const Key('current_password'),
        label: 'Current password',
        controller: _current,
        obscure: true,
      ),
      LabeledField(
        key: const Key('new_password'),
        label: 'New password',
        controller: _new,
        obscure: true,
        helper: '8 or more characters, with a letter and a number.',
        error: _newError,
      ),
      LabeledField(
        key: const Key('again_password'),
        label: 'New password again',
        controller: _again,
        obscure: true,
        error: _againError,
      ),
      const Text(
        'Forgot the current one? Log out and use the reset link.',
        style: muted,
      ),
    ],
  );
}

class SoundAlertsScreen extends StatefulWidget {
  const SoundAlertsScreen({super.key});

  @override
  State<SoundAlertsScreen> createState() => _SoundAlertsScreenState();
}

class _SoundAlertsScreenState extends State<SoundAlertsScreen> {
  bool _reminders = true, _banner = true;

  @override
  void initState() {
    super.initState();
    Cues.instance.load();
    () async {
      final reminders = await Reminders.instance.on;
      final banner =
          await LocalStore.instance.read(AlertsCenter.bannerKey) != '0';
      if (mounted) {
        setState(() {
          _reminders = reminders;
          _banner = banner;
        });
      }
    }();
  }

  @override
  Widget build(BuildContext context) {
    final cues = Cues.instance;
    Widget toggle(
      String title,
      String? subtitle,
      bool value,
      ValueChanged<bool> onChanged,
    ) => SwitchListTile(
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle),
      value: value,
      onChanged: onChanged,
    );
    return ValueListenableBuilder(
      valueListenable: cues.prefs,
      builder: (context, prefs, _) => AppPage(
        title: 'Sound and alerts',
        subtitle: 'For this phone only',
        children: [
          const Heading('Sound and vibration'),
          ListCard([
            toggle(
              'Sound',
              null,
              prefs.sound,
              (v) => cues.update(prefs.copyWith(sound: v)),
            ),
            if (!isDesktop)
              toggle(
                'Vibration',
                null,
                prefs.haptics,
                (v) => cues.update(prefs.copyWith(haptics: v)),
              ),
            toggle(
              'Clock ticks',
              'The last five seconds',
              prefs.ticks,
              (v) => cues.update(prefs.copyWith(ticks: v)),
            ),
          ]),
          const Heading('Alerts'),
          ListCard([
            if (!isDesktop)
              toggle(
                'Start reminders',
                '1 hour and 10 minutes before',
                _reminders,
                (v) {
                  setState(() => _reminders = v);
                  Reminders.instance.setOn(v);
                },
              ),
            toggle(
              'Alerts while Crex is open',
              'At the top of the screen',
              _banner,
              (v) {
                setState(() => _banner = v);
                LocalStore.instance.write(
                  AlertsCenter.bannerKey,
                  v ? null : '0',
                );
              },
            ),
          ]),
          Text(
            isDesktop
                ? 'Alerts show while Crex is open and wait for you in the list.'
                : 'A closed phone only gets start reminders. Other alerts wait for you in the list.',
            style: muted,
          ),
        ],
      ),
    );
  }
}

class DeleteAccountScreen extends StatefulWidget {
  const DeleteAccountScreen({
    super.key,
    required this.auth,
    required this.auctions,
    required this.rooms,
  });

  final AuthRepository auth;
  final AuctionRepository auctions;
  final List<RoomSummary> rooms;

  @override
  State<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends State<DeleteAccountScreen> {
  final _password = TextEditingController();
  String? _problem;
  bool _busy = false;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Iterable<RoomSummary> get _unfinished =>
      widget.rooms.where((r) => r.auctioneer && r.status != 'finished');

  Future<void> _delete() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      // Typing it now is what lets the server accept the deletion.
      await widget.auth.confirmPassword(_password.text);
      for (final room in _unfinished) {
        await widget.auctions.deletePhotos(room.id);
      }
      await widget.auctions.call('delete_account');
      await widget.auth.signOut();
    } on AuthError catch (e) {
      _problem = e.failure == AuthFailure.invalidCredentials
          ? 'That is not your password.'
          : messageFor(e.failure);
    } on AuctionError catch (e) {
      _problem = auctionMessage(e.code);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final live = _unfinished
        .where((r) => r.status == 'live' && !r.practice)
        .firstOrNull;
    if (live != null) {
      return AppPage(
        title: 'Delete account',
        footer: [
          ActionButton.plain('Back', onPressed: () => Navigator.pop(context)),
        ],
        children: [
          EmptyState(
            '!',
            'Finish your live auction first',
            '${live.name} is running and you are its auctioneer.',
          ),
        ],
      );
    }
    final cancelled = _unfinished.length;
    Widget item(String mark, String title, String subtitle) => RowItem(
      lead: Avatar(mark, colour: AppColors.background),
      title: title,
      subtitle: subtitle,
    );
    return AppPage(
      title: 'Delete account',
      subtitle: 'This cannot be undone',
      footer: [
        ActionButton.danger(
          'Delete my account',
          onPressed: _busy ? null : _delete,
        ),
        ActionButton.plain(
          'Keep my account',
          onPressed: () => Navigator.pop(context),
        ),
      ],
      children: [
        if (_problem != null) Callout.bad('Not deleted', _problem!),
        ListCard([
          item('✕', 'Removed', 'Your account, name, email and private notes'),
          if (cancelled > 0)
            item(
              '✕',
              'Cancelled',
              '${plural(cancelled, 'auction')} you have not finished',
            ),
          item('✓', 'Kept', 'Finished auctions, without you'),
        ]),
        LabeledField(
          key: const Key('delete_password'),
          label: 'Your password',
          controller: _password,
          obscure: true,
        ),
      ],
    );
  }
}

class LegalScreen extends StatelessWidget {
  const LegalScreen(this.title, this.sections, {super.key});

  final String title;
  final List<(String, String)> sections;

  @override
  Widget build(BuildContext context) => AppPage(
    title: title,
    subtitle: 'Draft',
    children: [
      for (final (heading, text) in sections) ...[Heading(heading), Text(text)],
    ],
  );
}
