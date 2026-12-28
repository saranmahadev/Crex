/// Keyboard shortcuts for the live screens on a computer.
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../platform/kind.dart';

class LiveKeys extends StatefulWidget {
  const LiveKeys({super.key, required this.keys, required this.child});

  final Map<LogicalKeyboardKey, VoidCallback> keys;
  final Widget child;

  @override
  State<LiveKeys> createState() => _LiveKeysState();
}

class _LiveKeysState extends State<LiveKeys> {
  final _node = FocusNode(debugLabel: 'live keys');

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    // Only when nothing else has the keyboard: a focused button or text box
    // keeps its own Enter and Space.
    if (event is! KeyDownEvent || !node.hasPrimaryFocus) {
      return KeyEventResult.ignored;
    }
    final action = widget.keys[event.logicalKey];
    if (action == null) return KeyEventResult.ignored;
    action();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => !isDesktop
      ? widget.child
      : Focus(
          focusNode: _node,
          autofocus: true,
          onKeyEvent: _onKey,
          child: widget.child,
        );
}
