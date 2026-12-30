import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../data/app_state.dart';
import '../data/models.dart';
import '../data/money.dart';
import 'home_screen.dart' show describeDay;
import 'theme.dart';
import 'widgets.dart';

/// Opens the form for a new expense, or to change [expense].
Future<void> showExpenseSheet(BuildContext context, {Expense? expense}) => showModalBottomSheet(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  constraints: const BoxConstraints(maxWidth: 560),
  builder: (_) => _ExpenseSheet(expense: expense),
);

class _ExpenseSheet extends StatefulWidget {
  const _ExpenseSheet({this.expense});

  final Expense? expense;

  @override
  State<_ExpenseSheet> createState() => _ExpenseSheetState();
}

class _ExpenseSheetState extends State<_ExpenseSheet> {
  late final Expense? _old = widget.expense;
  late final _amount = TextEditingController(text: _old == null ? '' : moneyToInput(_old.amount));
  late final _title = TextEditingController(text: _old?.title);
  late Category _category = _old?.category ?? Category.groceries;
  late DateTime _day = _old?.day ?? dateOnly(DateTime.now());

  /// New expenses go to the house unless switched off.
  late bool _forHouse = _old == null || _old.houseId != null;
  bool _askForAmount = false;

  @override
  void dispose() {
    _amount.dispose();
    _title.dispose();
    super.dispose();
  }

  void _save() {
    final amount = parseMoney(_amount.text);
    if (amount == null) {
      setState(() => _askForAmount = true);
      return;
    }
    final app = AppScope.of(context);
    final fromPastHouse = _old != null && app.isFromPastHouse(_old);
    HapticFeedback.lightImpact();
    saveInBackground(
      app.saveExpense(
        Expense(
          id: _old?.id ?? app.newExpenseId(),
          userId: app.uid,
          houseId: fromPastHouse ? _old.houseId : (_forHouse ? app.house?.id : null),
          amount: amount,
          title: _title.text.trim(),
          category: _category,
          day: _day,
          createdAt: _old?.createdAt,
        ),
        replacing: _old,
      ),
    );
    Navigator.pop(context);
  }

  void _delete() {
    final app = AppScope.of(context);
    final old = _old!;
    saveInBackground(app.deleteExpense(old));
    Navigator.pop(context);
    showMessage(
      'Deleted ${old.label}',
      action: 'Undo',
      onAction: () => saveInBackground(app.saveExpense(old)),
    );
  }

  Future<void> _pickDay() async {
    final today = dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(today.year - 5),
      lastDate: today,
    );
    if (picked != null) setState(() => _day = picked);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = context.colors;
    final house = app.house;
    final old = _old;
    final fromPastHouse = old != null && app.isFromPastHouse(old);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 8, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(old == null ? 'Add expense' : 'Edit expense', style: context.text.titleMedium),
                ),
                if (old != null)
                  IconButton(
                    tooltip: 'Delete expense',
                    onPressed: _delete,
                    icon: Icon(Icons.delete_outline, color: c.danger),
                  ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.pop(context),
                  icon: Icon(Icons.close, color: c.muted),
                ),
              ],
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _AmountField(
                    controller: _amount,
                    symbol: currencySymbol(app.currency),
                    autofocus: old == null,
                    onChanged: () {
                      if (_askForAmount) setState(() => _askForAmount = false);
                    },
                  ),
                  if (_askForAmount)
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        'Enter how much it cost',
                        textAlign: TextAlign.center,
                        style: context.text.bodyMedium?.copyWith(color: c.danger),
                      ),
                    ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('title'),
                    controller: _title,
                    maxLength: 80,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.done,
                    decoration: const InputDecoration(
                      hintText: 'What was it for? (optional)',
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 14),
                  _CategoryGrid(selected: _category, onSelect: (value) => setState(() => _category = value)),
                  const SizedBox(height: 14),
                  Panel(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        ListTile(
                          minTileHeight: 54,
                          leading: Icon(Icons.calendar_today_outlined, size: 21, color: c.muted),
                          title: Text(describeDay(_day), style: context.text.bodyLarge),
                          trailing: Icon(Icons.chevron_right, color: c.muted),
                          onTap: _pickDay,
                        ),
                        if (fromPastHouse) ...[
                          const Divider(),
                          ListTile(
                            leading: Icon(Icons.cottage_outlined, size: 21, color: c.muted),
                            title: Text(
                              'This was added to a house you have left. Changes here only affect your own list.',
                              style: context.text.bodySmall?.copyWith(color: c.muted),
                            ),
                          ),
                        ] else if (house != null) ...[
                          const Divider(),
                          SwitchListTile(
                            key: const Key('forHouse'),
                            value: _forHouse,
                            onChanged: (value) {
                              HapticFeedback.selectionClick();
                              setState(() => _forHouse = value);
                            },
                            secondary: Icon(Icons.cottage_outlined, size: 21, color: c.muted),
                            title: Text('Add to ${house.name}', style: context.text.bodyLarge),
                            subtitle: Text(
                              _forHouse ? 'Everyone in the house can see it' : 'Only you can see it',
                              style: context.text.bodySmall?.copyWith(color: c.muted),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: PressScale(
                child: FilledButton(
                  key: const Key('save'),
                  onPressed: _save,
                  child: Text(old == null ? 'Add expense' : 'Save changes'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AmountField extends StatelessWidget {
  const _AmountField({
    required this.controller,
    required this.symbol,
    required this.autofocus,
    required this.onChanged,
  });

  final TextEditingController controller;
  final String symbol;
  final bool autofocus;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final style = context.text.displaySmall!.copyWith(fontSize: 48);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          symbol,
          style: style.copyWith(color: c.muted, fontSize: 32, fontWeight: FontWeight.w500),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: IntrinsicWidth(
            child: TextField(
              key: const Key('amount'),
              controller: controller,
              autofocus: autofocus,
              onChanged: (_) => onChanged(),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [AmountFormatter()],
              style: style,
              decoration: InputDecoration(
                filled: false,
                hintText: '0',
                hintStyle: style.copyWith(color: c.muted.withValues(alpha: 0.5)),
                contentPadding: EdgeInsets.zero,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                semanticCounterText: '',
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Lets through only an amount: up to nine digits and two decimals. Phones set
/// to a language that writes decimals with a comma can type one.
class AmountFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final commaIsDecimal =
        NumberFormat.decimalPattern(
          WidgetsBinding.instance.platformDispatcher.locale.toString(),
        ).symbols.DECIMAL_SEP ==
        ',';
    final text = newValue.text.replaceAll(',', commaIsDecimal ? '.' : '');
    if (!RegExp(r'^\d{0,9}(\.\d{0,2})?$').hasMatch(text)) return oldValue;
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: newValue.selection.end.clamp(0, text.length)),
    );
  }
}

class _CategoryGrid extends StatelessWidget {
  const _CategoryGrid({required this.selected, required this.onSelect});

  final Category selected;
  final ValueChanged<Category> onSelect;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var row = 0; row < Category.values.length; row += 5) ...[
        if (row > 0) const SizedBox(height: 8),
        Row(
          children: [
            for (final (i, category) in Category.values.skip(row).take(5).indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(child: _tile(context, category)),
            ],
          ],
        ),
      ],
    ],
  );

  Widget _tile(BuildContext context, Category category) {
    final c = context.colors;
    final on = category == selected;
    return Semantics(
      button: true,
      selected: on,
      inMutuallyExclusiveGroup: true,
      child: GestureDetector(
        onTap: () => onSelect(category),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          curve: easeOut,
          height: 66,
          padding: const EdgeInsets.symmetric(horizontal: 2),
          decoration: BoxDecoration(
            color: on ? c.tint : c.card,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: on ? c.accent : c.line, width: on ? 1.5 : 1),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(category.icon, size: 22, color: on ? c.accent : c.muted),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  category.label,
                  maxLines: 1,
                  style: context.text.bodySmall?.copyWith(
                    fontSize: 12,
                    height: 1.2,
                    fontWeight: on ? FontWeight.w600 : FontWeight.w500,
                    color: on ? c.accent : c.ink,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
