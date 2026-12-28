/// The building blocks of the auction screens.
library;

import 'package:material_ui/material_ui.dart';

import '../auction/money.dart';
import 'app_colors.dart';
import 'app_theme.dart';

TextStyle display(double size, [Color color = AppColors.primary]) => TextStyle(
  fontFamily: AppFonts.display,
  fontSize: size,
  fontWeight: FontWeight.w700,
  color: color,
  height: 1.15,
);

const muted = TextStyle(fontSize: 13, color: AppColors.muted);

/// "#3B82C4" from the server as a colour.
Color teamColour(String hex) => Color(
  0xFF000000 | (int.tryParse(hex.replaceFirst('#', ''), radix: 16) ?? 0xB7F34A),
);

/// The Crex Points symbol: stumps inside a C.
class CpSymbol extends StatelessWidget {
  const CpSymbol({super.key, required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _CpPainter(color));
}

class _CpPainter extends CustomPainter {
  _CpPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(const Rect.fromLTWH(2, 2, 20, 20), .7, 4.9, false, line);
    line.strokeWidth = 2;
    for (final x in const [9.0, 12.4, 15.8]) {
      canvas.drawLine(Offset(x, 8.5), Offset(x, 16.5), line);
    }
    canvas.drawLine(
      const Offset(8.6, 7),
      const Offset(16.2, 7),
      line..strokeWidth = 1.4,
    );
  }

  @override
  bool shouldRepaint(_CpPainter old) => old.color != color;
}

/// An amount of Crex Points. Long press shows the exact figure.
class CpAmount extends StatelessWidget {
  const CpAmount(
    this.value, {
    super.key,
    this.size = 15,
    this.color = AppColors.primary,
  });

  final int value;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: '$value CP',
    child: Semantics(
      label: '${formatCp(value)} Crex Points',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CpSymbol(size: size, color: color),
          SizedBox(width: size * .2),
          Text(formatCp(value), style: display(size, color)),
        ],
      ),
    ),
  );
}

/// A square button with an icon, and a count when there is one.
class SquareButton extends StatelessWidget {
  const SquareButton({
    super.key,
    required this.label,
    required this.child,
    required this.onPressed,
    this.badge,
    this.size = 48,
    this.colour = AppColors.surface,
    this.ink = AppColors.primary,
  });

  /// Read out, and shown on long press or hover.
  final String label;
  final Widget child;
  final VoidCallback? onPressed;
  final int? badge;
  final double size;
  final Color colour;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    final button = SizedBox.square(
      dimension: size,
      child: Material(
        color: colour,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: colour == AppColors.surface
              ? const BorderSide(color: AppColors.outline)
              : BorderSide.none,
        ),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(14),
          child: IconTheme(
            data: IconThemeData(color: ink, size: 22),
            child: Center(child: child),
          ),
        ),
      ),
    );
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        child: (badge ?? 0) == 0
            ? button
            : Badge(
                label: Text('$badge'),
                backgroundColor: AppColors.primary,
                textColor: AppColors.accent,
                child: button,
              ),
      ),
    );
  }
}

/// Dark header, scrolling body and actions pinned to the bottom.
class AppPage extends StatelessWidget {
  const AppPage({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.tabs,
    this.footer = const [],
    this.children = const [],
    this.body,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget? tabs;
  final List<Widget> footer;
  final List<Widget> children;

  /// Replaces the list built from [children].
  final Widget? body;

  /// From this width the buttons move beside the content.
  static const wide = 900.0;

  @override
  Widget build(BuildContext context) {
    final side = footer.isNotEmpty && MediaQuery.sizeOf(context).width >= wide;
    final content = Column(
      children: [
        if (tabs != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: tabs,
          ),
        Expanded(
          child:
              body ??
              ListView(
                padding: const EdgeInsets.all(16),
                children: spaced(children),
              ),
        ),
      ],
    );
    // Long lines are hard to read across a whole computer screen.
    final centred = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: content,
      ),
    );
    return Scaffold(
      body: Column(
        children: [
          _header(context),
          Expanded(
            child: side
                ? Row(
                    children: [
                      Expanded(child: centred),
                      const VerticalDivider(width: 1),
                      SizedBox(width: 400, child: _sidePanel()),
                    ],
                  )
                : centred,
          ),
        ],
      ),
      // A bottom bar, so messages appear above the buttons instead of on them.
      bottomNavigationBar: side || footer.isEmpty ? null : _footer(context),
    );
  }

  Widget _sidePanel() => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: spaced(footer, 10),
      ),
    ),
  );

  Widget _footer(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .45,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: spaced(footer, 8),
          ),
        ),
      ),
    ),
  );

  Widget _header(BuildContext context) {
    final back = Navigator.of(context).canPop();
    return Container(
      padding: EdgeInsets.fromLTRB(
        back ? 4 : 20,
        10 + MediaQuery.paddingOf(context).top,
        16,
        14,
      ),
      decoration: const BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
      ),
      child: Row(
        children: [
          if (back)
            IconButton(
              tooltip: 'Back',
              color: AppColors.surface,
              icon: const Icon(Icons.arrow_back),
              onPressed: () => Navigator.of(context).maybePop(),
            ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: display(22, AppColors.surface),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.onDarkMuted,
                    ),
                  ),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

List<Widget> spaced(List<Widget> children, [double gap = 10]) => [
  for (var i = 0; i < children.length; i++) ...[
    if (i > 0) SizedBox(height: gap),
    children[i],
  ],
];

class CardBox extends StatelessWidget {
  const CardBox({
    super.key,
    required this.child,
    this.colour,
    this.padding = 14,
    this.onTap,
  });

  final Widget child;
  final Color? colour;
  final double padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: colour ?? AppColors.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: colour == null
          ? const BorderSide(color: AppColors.outline)
          : BorderSide.none,
    ),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Padding(padding: EdgeInsets.all(padding), child: child),
    ),
  );
}

/// A card of rows separated by hairlines.
class ListCard extends StatelessWidget {
  const ListCard(this.rows, {super.key});

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => CardBox(
    padding: 0,
    child: Column(
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0)
            const Divider(
              height: 1,
              indent: 14,
              endIndent: 14,
              color: AppColors.background,
            ),
          rows[i],
        ],
      ],
    ),
  );
}

class RowItem extends StatelessWidget {
  const RowItem({
    super.key,
    this.lead,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
  });

  final Widget? lead;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(
          children: [
            if (lead != null) ...[lead!, const SizedBox(width: 12)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (subtitle != null)
                    Text(subtitle!, style: muted.copyWith(fontSize: 12)),
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
          ],
        ),
      ),
    ),
  );
}

class Avatar extends StatelessWidget {
  const Avatar(
    this.text, {
    super.key,
    this.colour = AppColors.background,
    this.size = 40,
    this.photo,
  });

  final String text;
  final Color colour;
  final double size;
  final String? photo;

  @override
  Widget build(BuildContext context) {
    final label = Text(
      text,
      style: display(
        size * .34,
        colour.computeLuminance() < .3 ? AppColors.surface : AppColors.primary,
      ),
    );
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: colour,
          borderRadius: BorderRadius.circular(size * .32),
        ),
        child: photo == null
            ? label
            : Image.network(
                photo!,
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => label,
              ),
      ),
    );
  }
}

class Tag extends StatelessWidget {
  const Tag(
    this.text, {
    super.key,
    this.colour = AppColors.background,
    this.ink = AppColors.muted,
  });

  const Tag.on(this.text, {super.key})
    : colour = AppColors.accent,
      ink = AppColors.primary;
  const Tag.warn(this.text, {super.key})
    : colour = AppColors.warningContainer,
      ink = AppColors.warning;
  const Tag.bad(this.text, {super.key})
    : colour = AppColors.errorContainer,
      ink = AppColors.error;

  final String text;
  final Color colour;
  final Color ink;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: ShapeDecoration(color: colour, shape: const StadiumBorder()),
    child: Text(
      text,
      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: ink),
    ),
  );
}

/// A coloured message with a heading.
class Callout extends StatelessWidget {
  const Callout(
    this.title,
    this.message, {
    super.key,
    this.colour = AppColors.warningContainer,
    this.ink = AppColors.warning,
  });

  const Callout.bad(this.title, this.message, {super.key})
    : colour = AppColors.errorContainer,
      ink = AppColors.error;
  const Callout.good(this.title, this.message, {super.key})
    : colour = AppColors.accent,
      ink = AppColors.primary;

  final String title;
  final String message;
  final Color colour;
  final Color ink;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: CardBox(
      colour: colour,
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: display(17, ink)),
            const SizedBox(height: 4),
            Text(message, style: TextStyle(fontSize: 13, color: ink)),
          ],
        ),
      ),
    ),
  );
}

class Heading extends StatelessWidget {
  const Heading(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Text(text, style: display(15)),
  );
}

class StatRow extends StatelessWidget {
  const StatRow(this.stats, {super.key});
  final List<(String, String)> stats;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (var i = 0; i < stats.length; i++) ...[
        if (i > 0) const SizedBox(width: 8),
        Expanded(
          child: CardBox(
            padding: 10,
            child: SizedBox(
              width: double.infinity,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    stats[i].$1,
                    style: muted.copyWith(fontSize: 11),
                    maxLines: 1,
                  ),
                  Text(stats[i].$2, style: display(17), maxLines: 1),
                ],
              ),
            ),
          ),
        ),
      ],
    ],
  );
}

/// One choice out of a few, shown side by side.
class Segments<T> extends StatelessWidget {
  const Segments({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
  });

  final Map<T, String> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: AppColors.outline),
    ),
    child: Row(
      children: [
        for (final MapEntry(:key, value: label) in options.entries)
          Expanded(
            child: Semantics(
              button: true,
              selected: key == value,
              child: InkWell(
                borderRadius: BorderRadius.circular(11),
                onTap: () => onChanged(key),
                child: Container(
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: key == value ? AppColors.primary : null,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: key == value ? AppColors.surface : AppColors.muted,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// Toggles that wrap onto more lines.
class Chips<T> extends StatelessWidget {
  const Chips({
    super.key,
    required this.options,
    required this.selected,
    required this.onTap,
  });

  final Map<T, String> options;
  final Set<T> selected;
  final ValueChanged<T> onTap;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 4,
    children: [
      for (final MapEntry(:key, :value) in options.entries)
        FilterChip(
          label: Text(value),
          selected: selected.contains(key),
          showCheckmark: false,
          selectedColor: AppColors.accent,
          backgroundColor: AppColors.surface,
          side: const BorderSide(color: AppColors.outline),
          shape: const StadiumBorder(),
          onSelected: (_) => onTap(key),
        ),
    ],
  );
}

enum ButtonKind { primary, plain, dark, danger }

class ActionButton extends StatelessWidget {
  const ActionButton(
    this.label, {
    super.key,
    required this.onPressed,
    this.kind = ButtonKind.primary,
    this.child,
  });

  const ActionButton.plain(this.label, {super.key, required this.onPressed})
    : kind = ButtonKind.plain,
      child = null;
  const ActionButton.danger(this.label, {super.key, required this.onPressed})
    : kind = ButtonKind.danger,
      child = null;
  const ActionButton.dark(this.label, {super.key, required this.onPressed})
    : kind = ButtonKind.dark,
      child = null;

  final String label;
  final VoidCallback? onPressed;
  final ButtonKind kind;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final content = child ?? Text(label, textAlign: TextAlign.center);
    return switch (kind) {
      ButtonKind.primary => FilledButton(onPressed: onPressed, child: content),
      ButtonKind.dark => FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: AppColors.surface,
        ),
        child: content,
      ),
      _ => OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: AppColors.surface,
          foregroundColor: kind == ButtonKind.danger
              ? AppColors.error
              : AppColors.primary,
        ),
        child: content,
      ),
    };
  }
}

/// Buttons side by side.
class ButtonRow extends StatelessWidget {
  const ButtonRow(this.children, {super.key});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (var i = 0; i < children.length; i++) ...[
        if (i > 0) const SizedBox(width: 8),
        Expanded(child: children[i]),
      ],
    ],
  );
}

class EmptyState extends StatelessWidget {
  const EmptyState(this.mark, this.title, this.message, {super.key});

  final String mark;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 12),
    child: Column(
      children: [
        Avatar(mark, colour: AppColors.accent, size: 72),
        const SizedBox(height: 16),
        Text(title, style: display(21), textAlign: TextAlign.center),
        const SizedBox(height: 6),
        Text(
          message,
          style: muted.copyWith(fontSize: 14),
          textAlign: TextAlign.center,
        ),
      ],
    ),
  );
}

/// A sheet from the bottom. [builder] can rebuild itself with setState.
Future<T?> showSheet<T>(
  BuildContext context,
  List<Widget> Function(BuildContext, StateSetter) builder,
) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: AppColors.surface,
  builder: (context) => StatefulBuilder(
    builder: (context, setState) => SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: spaced(builder(context, setState)),
      ),
    ),
  ),
);

/// Asks before doing something that matters. True if confirmed.
Future<bool> confirm(
  BuildContext context,
  String title,
  String message,
  String action, {
  bool danger = false,
}) async =>
    await showSheet<bool>(
      context,
      (context, _) => [
        Text(title, style: display(21)),
        Callout('Check this', message),
        ActionButton(
          action,
          kind: danger ? ButtonKind.danger : ButtonKind.primary,
          onPressed: () => Navigator.pop(context, true),
        ),
        ActionButton.plain(
          'Cancel',
          onPressed: () => Navigator.pop(context, false),
        ),
      ],
    ) ??
    false;
