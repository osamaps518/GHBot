import 'package:flutter/material.dart';

import '../core/database.dart';
import '../core/theme.dart';
import '../foods/food.dart';
import '../l10n/app_localizations.dart';
import 'amount_input.dart';
import 'amount_screen.dart';
import 'entry.dart';
import 'meal.dart';
import 'move_day_sheet.dart';

/// Changes a logged entry's amount (its unit and count, or its grams) or its
/// day, or deletes it after asking. A new count in the entry's own unit
/// keeps the grams per unit it was logged with; another unit takes the
/// food's now (decision 39). The totals come from the entry's own values per
/// 100 g (decision 21). Both write to the phone's database, then close the screen, unless Back
/// closed it meanwhile.
class EntryEditScreen extends StatefulWidget {
  const EntryEditScreen({
    super.key,
    required this.database,
    required this.logged,
    required this.accountDay,
    required this.clock,
  });

  final AppDatabase database;
  final LoggedFood logged;

  /// The diary day the account was created on, `YYYY-MM-DD`: the earliest
  /// the entry can move to (decision 34).
  final String accountDay;

  /// The phone's clock, which gives the latest day the entry can move to.
  final DateTime Function() clock;

  @override
  State<EntryEditScreen> createState() => _EntryEditScreenState();
}

class _EntryEditScreenState extends State<EntryEditScreen> {
  FoodLogEntry get _entry => widget.logged.entry;

  late final _input = AmountInputController(
    food: widget.logged.food,
    start: _entry.amount,
    own: _entry.amount,
  );

  /// The day chosen in the move sheet, the entry's own until then.
  late var _day = _entry.diaryDay;

  /// Set once Save was tapped with an amount the server would refuse.
  var _showError = false;
  var _saving = false;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  /// Saves the amount and the day that changed, both or neither.
  Future<void> _save() async {
    final amount = _input.amount;
    if (amount == null) {
      setState(() => _showError = true);
      return;
    }
    setState(() => _saving = true);
    final database = widget.database;
    await database.transaction(() async {
      if (amount != _entry.amount) {
        await database.changeAmount(_entry.id, amount);
      }
      if (_day != _entry.diaryDay) await database.moveEntry(_entry.id, _day);
    });
    if (mounted && ModalRoute.of(context)!.isCurrent) Navigator.pop(context);
  }

  /// Opens the move sheet and keeps the day chosen there until Save. Today
  /// is read when the sheet opens, so a screen left open past 4:00 offers
  /// the new day.
  Future<void> _chooseDay() async {
    final l10n = AppLocalizations.of(context)!;
    final today = diaryDayOf(widget.clock());
    final chosen = await showMoveDaySheet(
      context,
      day: _day,
      firstDay: firstDiaryDay(widget.accountDay, today),
      today: today,
      meal: DiaryMeal(_entry.meal, _entry.mealName).label(l10n),
    );
    if (chosen != null && mounted) setState(() => _day = chosen);
  }

  /// Asks first, then deletes the entry and closes.
  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => _deleteDialog(context),
    );
    if (!(confirmed ?? false)) return;
    setState(() => _saving = true);
    await widget.database.deleteEntry(_entry.id);
    if (mounted && ModalRoute.of(context)!.isCurrent) Navigator.pop(context);
  }

  /// Names the food, its meal and day, and the calories that leave the
  /// day. Its text follows the dialog's own context, so it changes with the
  /// language while open.
  Widget _deleteDialog(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final languageCode = Localizations.localeOf(context).languageCode;
    return AlertDialog(
      title: Text(
        l10n.deleteConfirmationTitle(widget.logged.food.name(languageCode)),
      ),
      content: Text(
        l10n.deleteEntryBody(
          DiaryMeal(_entry.meal, _entry.mealName).label(l10n),
          diaryDateText(l10n, _entry.diaryDay),
          '${roundTenths(_entry.totals.calories)}',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(l10n.cancel),
        ),
        TextButton(
          style: deleteButtonStyle(Theme.of(context)),
          onPressed: () => Navigator.pop(context, true),
          child: Text(l10n.delete),
        ),
      ],
    );
  }

  /// Save stays off until the amount or the day differ from the entry's.
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(
        title: FoodHeading(food: widget.logged.food, per100g: _entry.per100g),
        actions: [
          TextButton.icon(
            style: deleteButtonStyle(Theme.of(context)),
            onPressed: _saving ? null : _delete,
            icon: const Icon(Icons.delete_outline),
            label: Text(l10n.delete),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: _input,
          builder: (context, _) {
            final amount = _input.amount;
            final changed = amount != _entry.amount || _day != _entry.diaryDay;
            return Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    children: [
                      if (_entry.refused) ...[
                        const _RefusedAlert(),
                        const SizedBox(height: 18),
                      ],
                      UnitChips(input: _input),
                      const SizedBox(height: 18),
                      AmountField(
                        input: _input,
                        showError: _showError && amount == null,
                      ),
                      const SizedBox(height: 18),
                      TotalsPreview(
                        totals: entryTotals(_entry.per100g, amount?.grams ?? 0),
                      ),
                      const SizedBox(height: 18),
                      _DayField(day: _day, onTap: _saving ? null : _chooseDay),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: changed && !_saving ? _save : null,
                      child: Text(l10n.save),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// "Date" over the entry's [day], such as "Monday, November 23". Tapping
/// it opens the move sheet.
class _DayField extends StatelessWidget {
  const _DayField({required this.day, required this.onTap});

  /// `YYYY-MM-DD`.
  final String day;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        Text(l10n.entryDate, style: theme.textTheme.titleSmall),
        OutlinedButton(
          style: dayFieldStyle(theme),
          onPressed: onTap,
          child: Row(
            spacing: 10,
            children: [
              const Icon(Icons.calendar_today_outlined, size: 20),
              Expanded(child: Text(diaryDateText(l10n, day))),
              Icon(
                Icons.chevron_right,
                size: 20,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Why a refused entry is open: the server didn't accept it, so it is only
/// on the phone until the trainee changes or deletes it.
class _RefusedAlert extends StatelessWidget {
  const _RefusedAlert();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.errorContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            Icon(Icons.error_outline, size: 20, color: colors.error),
            Expanded(
              child: Text(
                AppLocalizations.of(context)!.entryRefusedAlert,
                style: theme.textTheme.bodyMedium!.copyWith(
                  color: colors.onErrorContainer,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
