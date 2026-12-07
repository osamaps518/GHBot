import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../foods/food.dart';
import '../l10n/app_localizations.dart';
import 'entry.dart';

/// One choice among the unit chips: a unit of the food with its grams per
/// unit in thousandths, grams (no unit), or millilitres with the food's
/// density.
typedef AmountUnit = ({String? unit, int? unitGrams});

/// What the trainee has chosen and typed for an amount: a unit and a count
/// of it, or grams. Notifies on every change, chosen, typed or stepped.
///
/// The choices are the food's units in order, then grams, then millilitres
/// when the food has a density. When [own] is given (an entry being
/// changed), its unit is always a choice, at its own grams per unit, and
/// choosing it again brings back its count.
class AmountInputController extends ChangeNotifier {
  AmountInputController({
    required Food food,
    required EntryAmount start,
    this.own,
  }) : units = _choices(food, own),
       text = TextEditingController(text: _typed(start)) {
    chosen = units.firstWhere((choice) => choice.unit == start.unit);
    text.addListener(notifyListeners);
  }

  final EntryAmount? own;
  final List<AmountUnit> units;
  final TextEditingController text;
  late AmountUnit chosen;

  static List<AmountUnit> _choices(Food food, EntryAmount? own) {
    int? gramsPerUnit(String code) => switch (code) {
      _ when code == own?.unit => own!.unitGrams,
      mlUnit => food.density,
      _ => food.units[code],
    };
    return [
      for (final code in <String?>[...unitCodes, null, mlUnit])
        if (code == null)
          (unit: null, unitGrams: null)
        else if (gramsPerUnit(code) case final unitGrams?)
          (unit: code, unitGrams: unitGrams),
    ];
  }

  static String _typed(EntryAmount amount) => amount.unit == null
      ? formatTenths(amount.grams)
      : formatHundredths(amount.count!);

  /// The amount typed, or null when the server would refuse it.
  EntryAmount? get amount =>
      parseAmount(text.text, unit: chosen.unit, unitGrams: chosen.unitGrams);

  /// Switches to [choice]: the own count for the entry's own unit, otherwise
  /// 1 for a unit and 100 for grams or millilitres.
  void choose(AmountUnit choice) {
    chosen = choice;
    final restored = own != null && choice.unit == own!.unit;
    text.text = restored
        ? _typed(own!)
        : choice.unit == null || choice.unit == mlUnit
        ? '100'
        : '1';
    notifyListeners();
  }

  /// Changes the amount by [direction] steps (1 or −1): 10 g, 10 ml or half
  /// a unit. Null when that would leave it refused, which turns the button
  /// off.
  VoidCallback? step(int direction) {
    final unit = chosen.unit;
    final String changed;
    if (unit == null) {
      final grams = parseGrams(text.text);
      if (grams == null || grams + direction * 100 <= 0) return null;
      changed = formatTenths(grams + direction * 100);
    } else {
      final count = parseCount(text.text);
      final stepHundredths = unit == mlUnit ? 1000 : 50;
      if (count == null || count + direction * stepHundredths <= 0) return null;
      changed = formatHundredths(count + direction * stepHundredths);
    }
    final valid = parseAmount(changed, unit: unit, unitGrams: chosen.unitGrams);
    return valid == null ? null : () => text.text = changed;
  }

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }
}

/// The unit choices as chips under "Unit"; the chosen one is filled.
class UnitChips extends StatelessWidget {
  const UnitChips({super.key, required this.input});

  final AmountInputController input;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ListenableBuilder(
      listenable: input,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Text(l10n.unit, style: Theme.of(context).textTheme.titleSmall),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final choice in input.units)
                ChoiceChip(
                  label: Text(switch (choice.unit) {
                    null => l10n.unitGramsChip,
                    mlUnit => l10n.unitMlChip,
                    final code => l10n.unitName(code, 1),
                  }),
                  selected: choice == input.chosen,
                  onSelected: (_) {
                    if (choice != input.chosen) input.choose(choice);
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The amount field between the − and + buttons, with the unit's name after
/// the number. [showError] shows the rule the typed amount breaks; a count's
/// rule is long, so it wraps under the buttons as well as the field, which
/// only turns red.
class AmountField extends StatelessWidget {
  const AmountField({super.key, required this.input, required this.showError});

  final AmountInputController input;
  final bool showError;

  /// Under the field: what one of a unit weighs, "1 cup = 245 g", with up to
  /// 3 decimals, or what the typed millilitres weigh, "250 ml ≈ 258 g",
  /// rounded to whole grams.
  /// Nothing for grams, or for millilitres the server would refuse, or while
  /// the field shows its error.
  String? _hint(AppLocalizations l10n) {
    final unit = input.chosen.unit;
    if (unit == null) return null;
    if (unit == mlUnit) {
      final amount = input.amount;
      return amount == null
          ? null
          : l10n.mlWeightHint(
              formatHundredths(amount.count!),
              '${roundTenths(amount.grams)}',
            );
    }
    final unitGrams = input.chosen.unitGrams!;
    return l10n.unitWeightHint(
      l10n.unitName(unit, 1),
      formatThousandths(unitGrams),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: input,
      builder: (context, _) {
        final unit = input.chosen.unit;
        final count = parseCount(input.text.text) ?? 100;
        final hint = _hint(l10n);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            Text(l10n.amount, style: theme.textTheme.titleSmall),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 10,
              children: [
                IconButton(
                  tooltip: l10n.less,
                  style: stepButtonStyle(theme),
                  icon: const Icon(Icons.remove),
                  onPressed: input.step(-1),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 6,
                    children: [
                      TextField(
                        controller: input.text,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineSmall!.copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                        decoration: InputDecoration(
                          suffixText: unit == null
                              ? l10n.gramsUnit
                              : l10n.unitName(unit, count / 100),
                          suffixStyle: theme.textTheme.bodyLarge!.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          errorText: showError
                              ? (unit == null ? l10n.errorGrams : '')
                              : null,
                        ),
                      ),
                      if (hint != null && !showError)
                        Text(
                          hint,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall!.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: l10n.more,
                  style: stepButtonStyle(theme),
                  icon: const Icon(Icons.add),
                  onPressed: input.step(1),
                ),
              ],
            ),
            if (showError && unit != null)
              Text(
                l10n.errorCount,
                style: theme.textTheme.bodySmall!.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
          ],
        );
      },
    );
  }
}
