import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/app_state.dart';
import '../data/models.dart';
import '../data/money.dart';
import '../data/period.dart';
import '../data/report.dart';
import 'theme.dart';

final messengerKey = GlobalKey<ScaffoldMessengerState>();

void showMessage(String text, {String? action, VoidCallback? onAction}) {
  messengerKey.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(text),
        persist: false,
        action: action == null ? null : SnackBarAction(label: action, onPressed: onAction!),
      ),
    );
}

String describeError(Object error) => error is AppError ? error.message : friendlyMessage('');

/// For changes that show at once and sync on their own. Waiting would freeze
/// the screen when the phone is offline, so only failures are reported.
void saveInBackground(Future<void> change) {
  change.catchError((Object e) => showMessage(describeError(e)));
}

/// Keeps content a comfortable width on tablets and in landscape.
class PageWidth extends StatelessWidget {
  const PageWidth({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560), child: child),
  );
}

/// Shrinks slightly while pressed, so the tap is felt.
class PressScale extends StatefulWidget {
  const PressScale({super.key, required this.child});

  final Widget child;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _down = false;

  void _set(bool down) {
    if (_down != down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _set(true),
    onPointerUp: (_) => _set(false),
    onPointerCancel: (_) => _set(false),
    child: AnimatedScale(
      scale: _down ? 0.97 : 1,
      duration: const Duration(milliseconds: 140),
      curve: easeOut,
      child: widget.child,
    ),
  );
}

/// A full-width button that shows progress while it works, and says underneath
/// what went wrong if it fails.
class ActionButton extends StatefulWidget {
  const ActionButton({super.key, required this.label, required this.onPressed});

  final String label;

  /// Returning normally means it worked.
  final Future<void> Function() onPressed;

  @override
  State<ActionButton> createState() => ActionButtonState();
}

class ActionButtonState extends State<ActionButton> {
  bool _busy = false;
  String? _error;

  /// Same as a tap. Text fields call this from the keyboard's done key.
  Future<void> press() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onPressed();
    } catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PressScale(
        child: FilledButton(
          onPressed: _busy ? null : press,
          style: FilledButton.styleFrom(
            disabledBackgroundColor: context.colors.button.withValues(alpha: 0.6),
          ),
          child: _busy
              ? const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                )
              : Text(widget.label),
        ),
      ),
      if (_error case final error?)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Semantics(
            liveRegion: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.error_outline, size: 20, color: context.colors.danger),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(error, style: context.text.bodyMedium?.copyWith(color: context.colors.danger)),
                ),
              ],
            ),
          ),
        ),
    ],
  );
}

/// A row of choices with a thumb that slides to the selected one.
class Segmented<T> extends StatelessWidget {
  const Segmented({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.onNight = false,
  });

  final Map<T, String> options;
  final T selected;
  final ValueChanged<T> onChanged;

  /// True when it sits on the dark blue header.
  final bool onNight;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final index = options.keys.toList().indexOf(selected);
    final count = options.length;
    return Container(
      height: 44,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: onNight ? Palette.nightWall : Color.alphaBlend(c.ink.withValues(alpha: 0.06), c.page),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            alignment: Alignment(count == 1 ? 0 : -1 + 2 * index / (count - 1), 0),
            duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : quick,
            curve: easeOut,
            child: FractionallySizedBox(
              widthFactor: 1 / count,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: onNight ? Colors.white : c.thumb,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (final MapEntry(:key, :value) in options.entries)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: key == selected,
                    inMutuallyExclusiveGroup: true,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        if (key == selected) return;
                        HapticFeedback.selectionClick();
                        onChanged(key);
                      },
                      child: Center(
                        child: Text(
                          value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: key == selected
                                ? (onNight ? c.night : c.ink)
                                : (onNight ? Palette.nightMuted : c.muted),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Previous and next buttons around the name of a period. There is no next
/// past today.
class PeriodStepper extends StatelessWidget {
  const PeriodStepper({
    super.key,
    required this.period,
    required this.label,
    required this.onChanged,
    this.onNight = false,
  });

  final Period period;
  final String label;
  final ValueChanged<Period> onChanged;
  final bool onNight;

  @override
  Widget build(BuildContext context) {
    final color = onNight ? Palette.nightText : context.colors.ink;
    final hasNext = !period.next.start.isAfter(DateTime.now());
    final unit = period.kind.label.toLowerCase();
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        IconButton(
          tooltip: 'Previous $unit',
          color: color,
          onPressed: () => onChanged(period.previous),
          icon: const Icon(Icons.chevron_left),
        ),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.text.bodyMedium?.copyWith(fontWeight: FontWeight.w600, color: color),
          ),
        ),
        IconButton(
          tooltip: 'Next $unit',
          color: color,
          disabledColor: color.withValues(alpha: 0.3),
          onPressed: hasNext ? () => onChanged(period.next) : null,
          icon: const Icon(Icons.chevron_right),
        ),
      ],
    );
  }
}

/// An amount at the end of a row. A very long one shrinks to fit rather than
/// pushing its label off the screen.
class Amount extends StatelessWidget {
  const Amount(this.value, {super.key, this.style});

  final int value;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.36),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        formatMoney(value, AppScope.of(context).currency),
        style: (style ?? context.text.bodyLarge)?.copyWith(
          fontWeight: FontWeight.w600,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    ),
  );
}

class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.name, required this.color, this.size = 40});

  final String name;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final trimmed = name.trim();
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        child: Text(
          trimmed.isEmpty ? '?' : trimmed.characters.first.toUpperCase(),
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            color: inkOn(color),
            fontWeight: FontWeight.w700,
            fontSize: size * 0.42,
            height: 1,
          ),
        ),
      ),
    );
  }
}

class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(20)});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Material(
    color: context.colors.card,
    borderRadius: BorderRadius.circular(20),
    clipBehavior: Clip.antiAlias,
    child: Semantics(
      container: true,
      explicitChildNodes: true,
      child: Padding(padding: padding, child: child),
    ),
  );
}

/// What a [ReportLoader] knows right now.
class LoadedReport {
  const LoadedReport({this.report, this.stale = false, this.retry});

  final Report? report;

  /// True while the next period loads and [report] is still the last one.
  final bool stale;

  /// Set when loading failed.
  final VoidCallback? retry;
}

/// Loads a period's expenses, live.
class ReportLoader extends StatefulWidget {
  const ReportLoader({super.key, required this.period, required this.forHouse, required this.builder});

  final Period period;
  final bool forHouse;
  final Widget Function(BuildContext context, LoadedReport loaded) builder;

  @override
  State<ReportLoader> createState() => _ReportLoaderState();
}

class _ReportLoaderState extends State<ReportLoader> {
  StreamSubscription<List<Expense>>? _sub;
  (Period, String?)? _source;
  Report? _report;
  bool _stale = false;
  bool _failed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _listen();
  }

  @override
  void didUpdateWidget(ReportLoader old) {
    super.didUpdateWidget(old);
    _listen();
  }

  void _listen({bool again = false}) {
    final app = AppScope.of(context);
    if (app.profile == null) return;
    final forHouse = widget.forHouse && app.house != null;
    final period = widget.period;
    final source = (period, forHouse ? app.house!.id : app.profile!.uid);
    if (source == _source && !again) return;
    // Keep the last period on screen while the next loads, but never someone
    // else's figures.
    if (_source?.$2 != source.$2) _report = null;
    _source = source;
    _stale = _report != null;
    _failed = false;
    _sub?.cancel();
    _sub = app
        .watchExpenses(forHouse: forHouse, start: period.previous.start, end: period.end)
        .listen(
          (expenses) => setState(() {
            _report = Report.from(period, expenses);
            _stale = false;
          }),
          onError: (_) => setState(() => _failed = true),
        );
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(
    context,
    LoadedReport(
      report: _report,
      stale: _stale,
      retry: _failed ? () => setState(() => _listen(again: true)) : null,
    ),
  );
}

/// Shows a loaded report, or a way to try again.
class ReportBody extends StatelessWidget {
  const ReportBody({super.key, required this.loaded, required this.builder});

  final LoadedReport loaded;
  final Widget Function(Report report) builder;

  @override
  Widget build(BuildContext context) {
    if (loaded.retry case final retry?) {
      return Notice(
        icon: Icons.cloud_off_outlined,
        title: "Couldn't load your expenses",
        body: 'Check your connection, then try again.',
        action: 'Try again',
        onAction: retry,
      );
    }
    final report = loaded.report;
    if (report == null) return const SizedBox(height: 240);
    return AnimatedOpacity(
      opacity: loaded.stale ? 0.5 : 1,
      duration: const Duration(milliseconds: 150),
      child: builder(report),
    );
  }
}

/// What to show when there is nothing to list.
class Notice extends StatelessWidget {
  const Notice({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    this.action,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String body;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 32),
    child: Column(
      children: [
        Icon(icon, size: 32, color: context.colors.muted),
        const SizedBox(height: 12),
        Text(title, textAlign: TextAlign.center, style: context.text.titleMedium),
        const SizedBox(height: 4),
        Text(
          body,
          textAlign: TextAlign.center,
          style: context.text.bodyMedium?.copyWith(color: context.colors.muted),
        ),
        if (action != null) ...[
          const SizedBox(height: 16),
          OutlinedButton(onPressed: onAction, child: Text(action!)),
        ],
      ],
    ),
  );
}

/// Asks for one line of text. Returns null when cancelled or unchanged.
Future<String?> askForText(BuildContext context, {required String title, required String initial}) async {
  final controller = TextEditingController(text: initial);
  final result = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        maxLength: 40,
        textCapitalization: TextCapitalization.words,
        onSubmitted: (value) => Navigator.pop(context, value),
        decoration: const InputDecoration(counterText: ''),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(context, controller.text), child: const Text('Save')),
      ],
    ),
  );
  final trimmed = result?.trim() ?? '';
  return trimmed.isEmpty || trimmed == initial ? null : trimmed;
}

/// Asks before something that is hard to take back.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String body,
  required String action,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: context.colors.danger),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;
