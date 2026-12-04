import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/theme.dart';

/// MY TRACK wordmark header that stays legible on both dark and light AppBars
/// using the original wordmark asset without altering logo proportions.
class BrandWordmark extends StatelessWidget {
  const BrandWordmark({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    if (p.isDark) {
      return Semantics(
        label: 'MY TRACK',
        child: Image.asset('assets/images/wordmark.png', height: 26, fit: BoxFit.contain),
      );
    }
    return Semantics(
      label: 'MY TRACK',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: AppColors.brandDark, borderRadius: BorderRadius.circular(8)),
        child: Image.asset('assets/images/wordmark.png', height: 18, fit: BoxFit.contain),
      ),
    );
  }
}

/// Rounded surface card used for every grouped block.
class SectionCard extends StatelessWidget {
  const SectionCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.onTap, this.color});

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final content = Padding(padding: padding, child: child);
    return Material(
      color: color ?? p.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: !p.isDark && color == null ? BorderSide(color: p.border) : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: onTap == null ? content : InkWell(onTap: onTap, child: content),
    );
  }
}

/// Small uppercase label, e.g. `JARAK MINGGU INI`.
class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key, this.color});
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: TextStyle(
      color: color ?? context.palette.muted,
      fontSize: 11,
      fontWeight: FontWeight.w700,
      letterSpacing: 1.6,
    ),
  );
}

/// Section heading between cards.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.action, this.onAction});
  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 22, bottom: 10),
    child: Row(
      children: [
        Expanded(
          child: Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        ),
        if (action != null)
          GestureDetector(
            onTap: onAction,
            child: Text(
              action!,
              style: TextStyle(color: context.palette.accent, fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
      ],
    ),
  );
}

/// Large accent number with a small unit, e.g. `12.48 km`.
class BigMetric extends StatelessWidget {
  const BigMetric(this.value, {super.key, this.unit, this.size = 44, this.color});
  final String value;
  final String? unit;
  final double size;
  final Color? color;

  /// Scales down instead of overflowing when a long value meets a narrow column.
  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(
            value,
            style: TextStyle(
              color: color ?? p.accent,
              fontSize: size,
              fontWeight: FontWeight.w800,
              letterSpacing: -1,
              height: 1.05,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (unit != null) ...[
            const SizedBox(width: 6),
            Text(
              unit!,
              style: TextStyle(color: p.muted, fontSize: 14, fontWeight: FontWeight.w500),
            ),
          ],
        ],
      ),
    );
  }
}

/// Label + value + unit, used in two-column metric grids.
class MetricTile extends StatelessWidget {
  const MetricTile({super.key, required this.label, required this.value, this.unit, this.valueSize = 24});
  final String label;
  final String value;
  final String? unit;
  final double valueSize;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: TextStyle(color: p.muted, fontSize: 12)),
        const SizedBox(height: 4),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Flexible(
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: valueSize,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            // "— m" reads as data; a bare dash clearly means "not available".
            if (unit != null && value != placeholder) ...[
              const SizedBox(width: 4),
              Text(unit!, style: TextStyle(color: p.muted, fontSize: 12)),
            ],
          ],
        ),
      ],
    );
  }
}

/// Two-column grid of [MetricTile]s.
class MetricGrid extends StatelessWidget {
  const MetricGrid({super.key, required this.tiles, this.spacing = 16});
  final List<Widget> tiles;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < tiles.length; i += 2) {
      if (i > 0) rows.add(SizedBox(height: spacing));
      rows.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: tiles[i]),
            const SizedBox(width: 12),
            Expanded(child: i + 1 < tiles.length ? tiles[i + 1] : const SizedBox()),
          ],
        ),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: rows);
  }
}

/// Small rounded status label, e.g. `● MEREKAM`.
class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.label, this.color, this.icon});
  final String label;
  final Color? color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = color ?? p.accent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: c.withValues(alpha: p.isDark ? 0.15 : 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null)
            Icon(icon, size: 12, color: c)
          else
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(color: c, shape: BoxShape.circle),
            ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: c, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.4),
            ),
          ),
        ],
      ),
    );
  }
}

/// Single-select pill chips (sport, filter, period).
class PillChips<T> extends StatelessWidget {
  const PillChips({
    super.key,
    required this.options,
    required this.selected,
    required this.label,
    required this.onSelected,
  });

  final List<T> options;
  final T selected;
  final String Function(T) label;
  final ValueChanged<T>? onSelected;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final o in options)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Semantics(
                selected: o == selected,
                button: true,
                child: Material(
                  color: o == selected ? p.brandLime : p.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(22),
                    side: p.isDark ? BorderSide.none : BorderSide(color: o == selected ? p.chartAccent : p.inputBorder),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(22),
                    onTap: onSelected == null ? null : () => onSelected!(o),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 44, minWidth: 48),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        child: Center(
                          widthFactor: 1,
                          child: Text(
                            label(o),
                            style: TextStyle(
                              color: o == selected ? p.onBrandLime : p.text,
                              fontWeight: o == selected ? FontWeight.w700 : FontWeight.w500,
                              fontSize: 13,
                            ),
                          ),
                        ),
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
}

/// Full-width lime button with optional icon.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({super.key, required this.label, required this.onPressed, this.icon, this.loading = false});
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return FilledButton(
      onPressed: loading ? null : onPressed,
      child: loading
          ? SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: p.onBrandLime))
          : FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[Icon(icon, size: 22), const SizedBox(width: 8)],
                  Text(label),
                ],
              ),
            ),
    );
  }
}

/// Neutral full-width button on surface colour.
class SecondaryButton extends StatelessWidget {
  const SecondaryButton({super.key, required this.label, required this.onPressed, this.icon, this.danger = false});
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fg = danger ? p.error : p.text;
    final bg = danger ? p.errorTint : (p.isDark ? p.surface : p.surfaceHigh);
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.button + 4),
          side: p.isDark ? BorderSide.none : BorderSide(color: danger ? p.error.withValues(alpha: 0.35) : p.border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.button + 4),
          onTap: onPressed,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[Icon(icon, size: 20, color: fg), const SizedBox(width: 8)],
              Text(
                label,
                style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 15),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Grouped list of settings rows inside one card.
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SectionCard(
    padding: EdgeInsets.zero,
    child: Column(
      children: [
        for (var i = 0; i < children.length; i++) ...[if (i > 0) const Divider(indent: 16, endIndent: 16), children[i]],
      ],
    ),
  );
}

class SettingsTile extends StatelessWidget {
  const SettingsTile({super.key, required this.title, this.subtitle, this.trailing, this.onTap, this.leading});
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget? leading;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 60),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 14)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                    if (subtitle != null) ...[
                      const SizedBox(height: 3),
                      Text(subtitle!, style: TextStyle(color: p.muted, fontSize: 12)),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 12), trailing!],
            ],
          ),
        ),
      ),
    );
  }
}

/// Muted text for the right side of settings rows.
class TrailingText extends StatelessWidget {
  const TrailingText(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Text(text, style: TextStyle(color: context.palette.muted, fontSize: 14));
}

/// Rounded icon box used by activity rows and performance links.
class IconBox extends StatelessWidget {
  const IconBox(this.icon, {super.key, this.size = 44});
  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: p.limeTint, borderRadius: BorderRadius.circular(12)),
      child: Icon(icon, color: p.accent, size: size * 0.5),
    );
  }
}

/// Footnote under cards.
class Footnote extends StatelessWidget {
  const Footnote(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Text(text, style: TextStyle(color: context.palette.muted, fontSize: 12, height: 1.45)),
  );
}

/// Confirmation dialog; resolves to `true` when confirmed.
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  String confirm = 'Ya',
  bool destructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (c) {
      final p = c.palette;
      return AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            style: TextButton.styleFrom(foregroundColor: p.muted),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            style: TextButton.styleFrom(foregroundColor: destructive ? p.error : p.accent),
            child: Text(confirm),
          ),
        ],
      );
    },
  );
  return result ?? false;
}

void showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Standard page padding for scrollable content.
const pagePadding = EdgeInsets.fromLTRB(20, 4, 20, 28);

/// Pushes [page] on the nearest navigator (keeps the bottom bar visible).
Future<T?> openPage<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(MaterialPageRoute<T>(builder: (_) => page));

/// Single text field dialog; resolves to the trimmed text or `null`.
Future<String?> promptText(
  BuildContext context, {
  required String title,
  String initial = '',
  String? label,
  String confirm = 'Simpan',
  int maxLength = 60,
}) => showDialog<String>(
  context: context,
  builder: (_) => _TextPrompt(title: title, initial: initial, label: label, confirm: confirm, maxLength: maxLength),
);

class _TextPrompt extends StatefulWidget {
  const _TextPrompt({
    required this.title,
    required this.initial,
    required this.label,
    required this.confirm,
    required this.maxLength,
  });
  final String title;
  final String initial;
  final String? label;
  final String confirm;
  final int maxLength;

  @override
  State<_TextPrompt> createState() => _TextPromptState();
}

class _TextPromptState extends State<_TextPrompt> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _controller.text.trim();
    if (text.isNotEmpty) Navigator.pop(context, text);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: widget.maxLength,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(labelText: widget.label, counterText: ''),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          style: TextButton.styleFrom(foregroundColor: p.muted),
          child: const Text('Batal'),
        ),
        TextButton(onPressed: _submit, child: Text(widget.confirm)),
      ],
    );
  }
}

/// Centered placeholder for empty lists.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.message, this.action, this.onAction});
  final IconData icon;
  final String message;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 12),
      child: Column(
        children: [
          Icon(icon, size: 48, color: p.isDark ? p.surfaceHigh : p.muted.withValues(alpha: 0.45)),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(color: p.muted, height: 1.4),
          ),
          if (action != null) ...[
            const SizedBox(height: 14),
            OutlinedButton(onPressed: onAction, child: Text(action!)),
          ],
        ],
      ),
    );
  }
}

/// Rounded progress bar.
class ProgressBar extends StatelessWidget {
  const ProgressBar(this.value, {super.key, this.color, this.height = 6});
  final double value;
  final Color? color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: LinearProgressIndicator(
        value: value.clamp(0.0, 1.0),
        minHeight: height,
        color: color ?? p.chartAccent,
        backgroundColor: p.surfaceHigh,
      ),
    );
  }
}

/// Gold, silver and bronze for podium ranks (1–3).
Color medalColor(int rank) => switch (rank) {
  1 => const Color(0xFFFFC94D),
  2 => const Color(0xFFC9CED6),
  _ => const Color(0xFFD08A4E),
};

class Medal extends StatelessWidget {
  const Medal(this.rank, {super.key, this.size = 22});
  final int rank;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: rank == 1 ? 'Rekor pribadi' : 'Peringkat $rank',
    child: Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: medalColor(rank), shape: BoxShape.circle),
      child: rank == 1
          ? Icon(Icons.emoji_events_rounded, size: size * 0.62, color: AppColors.brandDark)
          : Text(
              '$rank',
              style: TextStyle(color: AppColors.brandDark, fontWeight: FontWeight.w900, fontSize: size * 0.5),
            ),
    ),
  );
}

/// Round avatar with the athlete's initials.
class InitialsAvatar extends StatelessWidget {
  const InitialsAvatar(this.name, {super.key, this.size = 40});
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    final initials = parts.isEmpty ? 'A' : (parts.first[0] + (parts.length > 1 ? parts.last[0] : '')).toUpperCase();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: p.brandLime,
        shape: BoxShape.circle,
        border: p.isDark ? null : Border.all(color: p.chartAccent),
      ),
      child: Text(
        initials,
        style: TextStyle(color: p.onBrandLime, fontWeight: FontWeight.w900, fontSize: size * 0.38),
      ),
    );
  }
}

/// Small label/value pair used in rows of statistics.
class StatColumn extends StatelessWidget {
  const StatColumn({super.key, required this.label, required this.value, this.crossAxisAlignment});
  final String label;
  final String value;
  final CrossAxisAlignment? crossAxisAlignment;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: crossAxisAlignment ?? CrossAxisAlignment.start,
    children: [
      Text(label, style: TextStyle(color: context.palette.muted, fontSize: 11)),
      const SizedBox(height: 3),
      Text(
        value,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, fontFeatures: [FontFeature.tabularFigures()]),
      ),
    ],
  );
}
