import 'dart:async';

import 'package:flutter/material.dart';

import '../core/database.dart';
import '../core/theme.dart';
import '../foods/food.dart';
import '../foods/own_food_form_screen.dart';
import '../l10n/app_localizations.dart';
import 'amount_input.dart';
import 'entry.dart';
import 'meal.dart';

/// The amount step: a unit and its count, or grams, the totals they give,
/// and the meal. Adding saves
/// the entry on the phone, on [diaryDay], and closes with `true`, unless Back
/// closed the step while it saved: then another screen is on top and stays
/// open. An own food has an edit icon in the bar: it opens the change form,
/// and the step goes on with the food as the phone stores it, or closes with
/// nothing once the food is deleted, there or by a pull (decision 31).
class AmountScreen extends StatefulWidget {
  const AmountScreen({
    super.key,
    required this.database,
    required this.food,
    required this.start,
    required this.diaryDay,
    required this.meal,
    required this.meals,
  });

  final AppDatabase database;
  final Food food;

  /// The amount to start with.
  final EntryAmount start;

  /// The day the diary showed when logging began, `YYYY-MM-DD`.
  final String diaryDay;

  /// The meal chosen at first, one of [meals].
  final DiaryMeal meal;

  /// The day's meals, in the diary's order.
  final List<DiaryMeal> meals;

  @override
  State<AmountScreen> createState() => _AmountScreenState();
}

class _AmountScreenState extends State<AmountScreen> {
  late final _input = AmountInputController(
    food: widget.food,
    start: widget.start,
  );
  late var _food = widget.food;
  late var _meal = widget.meal;

  /// Set once Add was tapped with an amount the server would refuse.
  var _showError = false;
  var _saving = false;
  var _editing = false;

  StreamSubscription<void>? _foodSaved;

  @override
  void initState() {
    super.initState();
    if (widget.food.own) {
      _foodSaved = widget.database.ownFoodSaved.listen((_) => _reloadFood());
    }
  }

  @override
  void dispose() {
    unawaited(_foodSaved?.cancel());
    _input.dispose();
    super.dispose();
  }

  /// Takes the phone's row of the food as the one shown and logged, after
  /// any change to an own food, so a change saved after the form was left
  /// shows too. The typed amount stays.
  Future<void> _reloadFood() async {
    final stored = await widget.database.storedFood(_food.id);
    if (mounted && stored != null && !stored.deleted) {
      setState(() => _food = stored);
    }
  }

  /// Opens the change form of the food, once, and not while Add saves. The
  /// food is stored first: the form changes the phone's row, which a food
  /// from the server may not have yet. A food deleted there closes this
  /// step, not a screen above it.
  Future<void> _edit() async {
    if (_saving || _editing) return;
    setState(() => _editing = true);
    try {
      await widget.database.storeFood(_food);
      if (!mounted || !ModalRoute.of(context)!.isCurrent) return;
      final changed = await Navigator.push<Food>(
        context,
        MaterialPageRoute(
          builder: (_) =>
              OwnFoodFormScreen(database: widget.database, food: _food),
        ),
      );
      if (changed == null || !mounted) return;
      if (changed.deleted) {
        Navigator.of(context).removeRoute(ModalRoute.of(context)!);
      } else {
        setState(() => _food = changed);
      }
    } finally {
      if (mounted) setState(() => _editing = false);
    }
  }

  Future<void> _log() async {
    if (_saving || _editing) return;
    final amount = _input.amount;
    if (amount == null) {
      setState(() => _showError = true);
      return;
    }
    setState(() => _saving = true);
    final logged = await widget.database.logEntry(
      food: _food,
      meal: _meal,
      amount: amount,
      diaryDay: widget.diaryDay,
      loggedAt: DateTime.now(),
    );
    if (mounted && ModalRoute.of(context)!.isCurrent) {
      Navigator.pop(context, logged ? true : null);
    }
  }

  /// The Add button sits below the scrolling part, not in
  /// `bottomNavigationBar`, so the keyboard doesn't cover it.
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(
        title: FoodHeading(food: _food, per100g: _food.per100g),
        actions: [
          if (_food.own)
            IconButton(
              tooltip: l10n.changeFoodTooltip,
              icon: const Icon(Icons.edit_outlined),
              onPressed: _saving || _editing ? null : _edit,
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListenableBuilder(
                listenable: _input,
                builder: (context, _) {
                  final amount = _input.amount;
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    children: [
                      UnitChips(input: _input),
                      const SizedBox(height: 18),
                      AmountField(
                        input: _input,
                        showError: _showError && amount == null,
                      ),
                      const SizedBox(height: 18),
                      TotalsPreview(
                        totals: entryTotals(_food.per100g, amount?.grams ?? 0),
                      ),
                      const SizedBox(height: 18),
                      _MealPicker(
                        meals: widget.meals,
                        chosen: _meal,
                        onChosen: (meal) => setState(() => _meal = meal),
                      ),
                    ],
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _saving || _editing ? null : _log,
                  child: Text(l10n.logButton(_meal.label(l10n))),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The food's name and the calories per 100 g: the food's own when logging
/// it, an entry's stored ones when changing it.
class FoodHeading extends StatelessWidget {
  const FoodHeading({super.key, required this.food, required this.per100g});

  final Food food;
  final Nutrients per100g;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(food.name(Localizations.localeOf(context).languageCode)),
        Text(
          AppLocalizations.of(context)!
              .caloriesPer100g('${roundTenths(per100g.calories)}'),
          style: theme.textTheme.bodySmall!.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// The entry's calories and macros for the amount typed, rounded to whole
/// numbers.
class TotalsPreview extends StatelessWidget {
  const TotalsPreview({super.key, required this.totals});

  final Nutrients totals;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final colors = TargetsColors.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
        child: Column(
          spacing: 24,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              spacing: 6,
              children: [
                Text(
                  '${roundTenths(totals.calories)}',
                  style: theme.textTheme.displaySmall!.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  l10n.caloriesUnit,
                  style: theme.textTheme.bodyLarge!.copyWith(color: muted),
                ),
              ],
            ),
            Row(
              spacing: 8,
              children: [
                for (final (name, tenths, color) in [
                  (l10n.protein, totals.protein, colors.protein),
                  (l10n.carbs, totals.carbs, colors.carbs),
                  (l10n.fat, totals.fat, colors.fat),
                ])
                  Expanded(
                    child: Column(
                      spacing: 4,
                      children: [
                        Container(
                          width: 24,
                          height: 4,
                          decoration: BoxDecoration(
                            color: color,
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                        Text(
                          name,
                          style: theme.textTheme.bodySmall!.copyWith(
                            color: muted,
                          ),
                        ),
                        Text(
                          '${roundTenths(tenths)} ${l10n.gramsUnit}',
                          style: theme.textTheme.titleMedium!.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The day's meals as chips; the chosen one is filled.
class _MealPicker extends StatelessWidget {
  const _MealPicker({
    required this.meals,
    required this.chosen,
    required this.onChosen,
  });

  final List<DiaryMeal> meals;
  final DiaryMeal chosen;
  final ValueChanged<DiaryMeal> onChosen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Text(l10n.meal, style: Theme.of(context).textTheme.titleSmall),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final meal in meals)
              ChoiceChip(
                label: Text(meal.label(l10n)),
                selected: meal == chosen,
                onSelected: (_) => onChosen(meal),
              ),
          ],
        ),
      ],
    );
  }
}
