import 'package:material_ui/material_ui.dart';

import '../../design/widgets.dart';
import '../auth_repository.dart';
import 'auth_messages.dart';

/// Shared by the form screens: one request at a time, and its failure.
mixin FormRequest<T extends StatefulWidget> on State<T> {
  bool busy = false;
  AuthFailure? failure;

  Future<void> send(Future<void> Function() request) async {
    if (busy) return;
    setState(() {
      busy = true;
      failure = null;
    });
    try {
      await request();
    } on AuthError catch (e) {
      if (mounted) setState(() => failure = e.failure);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  List<Widget> get notices => [
    if (failure case final f?)
      Notice(messageFor(f), warning: f == AuthFailure.offline),
  ];
}
