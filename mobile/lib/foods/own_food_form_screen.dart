import 'package:flutter/material.dart';

import '../core/database.dart';
import '../core/theme.dart';
import '../core/typed_number.dart';
import '../l10n/app_localizations.dart';
import 'food.dart';

/// The four values per 100 g the form asks for, named as
/// `targetsFieldLabel` names them, each with its most in tenths.
enum _Value {
  calories(maxCaloriesPer100g),
  protein(maxMacroPer100g),
  carbs(maxMacroPer100g),
  fat(maxMacroPer100g);

  const _Value(this.max);
  final int max;

  /// This value in [per100g], in tenths.
  int of(Nutrients per100g) => switch (this) {
    calories => per100g.calories,
    protein => per100g.protein,
    carbs => per100g.carbs,
    fat => per100g.fat,
  };
}

/// The form for an own food, new or changed: names, an optional barcode and
/// the values per 100 g. Save checks them as the server does (decision 38),
/// keeps the food on the phone, which works offline, and closes with it,
/// unless Back closed the form while it saved.
///
/// With a [food] the form changes it (decision 31): the fields start from
/// it, and a note says what was logged keeps its old values (decision 21).
class OwnFoodFormScreen extends StatefulWidget {
  const OwnFoodFormScreen({
    super.key,
    required this.database,
    this.food,
    this.name,
    this.barcode,
  });

  final AppDatabase database;

  /// The own food to change, or null for a new one.
  final Food? food;

  /// A name to start with: the text searched for. It goes in the Arabic
  /// field when it has an Arabic letter, otherwise in the English one. Not
  /// used with a [food].
  final String? name;

  /// A barcode to start with: the code scanned. Not used with a [food].
  final String? barcode;

  @override
  State<OwnFoodFormScreen> createState() => _OwnFoodFormScreenState();
}

class _OwnFoodFormScreenState extends State<OwnFoodFormScreen> {
  late final _startsArabic = RegExp(
    r'\p{Script=Arabic}',
    unicode: true,
  ).hasMatch(widget.name ?? '');
  late final _nameAr = TextEditingController(
    text: widget.food?.nameAr ?? (_startsArabic ? widget.name : null),
  );
  late final _nameEn = TextEditingController(
    text: widget.food?.nameEn ?? (_startsArabic ? null : widget.name),
  );
  late final _barcode = TextEditingController(
    text: widget.food?.barcode ?? widget.barcode,
  );
  late final _values = {
    for (final value in _Value.values)
      value: TextEditingController(
        text: switch (widget.food?.per100g) {
          final per100g? => formatTenths(value.of(per100g)),
          null => null,
        },
      ),
  };

  /// Set once Save was tapped with values the server would refuse: from
  /// then on, the form shows what to fix as it changes.
  var _showErrors = false;
  var _saving = false;

  @override
  void dispose() {
    for (final controller in [_nameAr, _nameEn, _barcode, ..._values.values]) {
      controller.dispose();
    }
    super.dispose();
  }

  _Draft get _draft => _Draft(
    nameAr: _nameAr.text,
    nameEn: _nameEn.text,
    barcode: _barcode.text,
    values: {
      for (final MapEntry(key: value, value: controller) in _values.entries)
        value: controller.text,
    },
  );

  Future<void> _save() async {
    final draft = _draft;
    final per100g = draft.per100g;
    if (!draft.valid || per100g == null) {
      setState(() => _showErrors = true);
      return;
    }
    if (_saving) return;
    setState(() => _saving = true);
    final changing = widget.food;
    final food = changing == null
        ? await widget.database.addOwnFood(
            nameAr: draft.nameAr,
            nameEn: draft.nameEn,
            per100g: per100g,
            barcode: draft.barcode,
          )
        : await widget.database.changeOwnFood(
            changing,
            nameAr: draft.nameAr,
            nameEn: draft.nameEn,
            per100g: per100g,
            barcode: draft.barcode,
          );
    _closeWith(food);
  }

  /// Asks first, then deletes the food and closes with it, as stored. The
  /// form takes no other save or delete from the first tap to the end.
  Future<void> _delete() async {
    if (_saving) return;
    setState(() => _saving = true);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => _DeleteDialog(food: widget.food!),
    );
    if (!mounted) return;
    if (!(confirmed ?? false) || !ModalRoute.of(context)!.isCurrent) {
      setState(() => _saving = false);
      return;
    }
    final food = await widget.database.deleteOwnFood(widget.food!.id);
    _closeWith(food);
  }

  /// Closes the form with [food], as stored, unless Back closed it or
  /// another screen covers it: then the form is free again.
  void _closeWith(Food food) {
    if (!mounted) return;
    if (ModalRoute.of(context)!.isCurrent) {
      Navigator.pop(context, food);
    } else {
      setState(() => _saving = false);
    }
  }

  void _changed() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final draft = _draft;
    final errors = _showErrors ? draft : null;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.food == null ? l10n.newFood : l10n.editFood),
        actions: [
          if (widget.food != null) ...[
            TextButton.icon(
              style: deleteButtonStyle(Theme.of(context)),
              onPressed: _saving ? null : _delete,
              icon: const Icon(Icons.delete_outline),
              label: Text(l10n.delete),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                children: [
                  _Names(
                    nameAr: _nameAr,
                    nameEn: _nameEn,
                    errors: errors,
                    onChanged: _changed,
                  ),
                  const SizedBox(height: 16),
                  _BarcodeField(
                    controller: _barcode,
                    error: errors?.barcodeWrong ?? false,
                    onChanged: _changed,
                  ),
                  const SizedBox(height: 20),
                  _ValuesHeading(changing: widget.food != null),
                  const SizedBox(height: 12),
                  for (final value in _Value.values) ...[
                    _ValueField(
                      value: value,
                      controller: _values[value]!,
                      error: errors?.wrongValues.contains(value) ?? false,
                      onChanged: _changed,
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (errors?.macrosOver100g ?? false) const _MacrosOver100g(),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _saving ? null : _save,
                  child: Text(l10n.save),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Asks whether to delete [food], saying what it means: gone from search
/// and scans, kept in the diary, no way back. Pops true on Delete.
class _DeleteDialog extends StatelessWidget {
  const _DeleteDialog({required this.food});

  final Food food;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final languageCode = Localizations.localeOf(context).languageCode;
    return AlertDialog(
      title: Text(l10n.deleteConfirmationTitle(food.name(languageCode))),
      content: Text(l10n.deleteFoodBody),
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
}

/// What the form holds, read as the server takes it: names trimmed, an
/// empty name or barcode as none, digits as Western ones, values in tenths.
class _Draft {
  _Draft({
    required String nameAr,
    required String nameEn,
    required String barcode,
    required Map<_Value, String> values,
  }) : nameAr = _orNone(nameAr.trim()),
       nameEn = _orNone(nameEn.trim()),
       barcode = _orNone(westernNumberText(barcode)),
       tenths = {
         for (final MapEntry(key: value, value: typed) in values.entries)
           value: parsePer100g(typed, value.max),
       };

  final String? nameAr;
  final String? nameEn;
  final String? barcode;

  /// Each value in tenths, or null when it isn't one the server takes.
  final Map<_Value, int?> tenths;

  bool get noName => nameAr == null && nameEn == null;
  bool get nameArWrong => !ownFoodNameFits(nameAr);
  bool get nameEnWrong => !ownFoodNameFits(nameEn);
  bool get barcodeWrong => !ownFoodBarcodeFits(barcode);

  Set<_Value> get wrongValues => {
    for (final MapEntry(key: value, value: tenths) in tenths.entries)
      if (tenths == null) value,
  };

  /// The four values, once each is one the server takes.
  Nutrients? get per100g => wrongValues.isEmpty
      ? Nutrients(
          calories: tenths[_Value.calories]!,
          protein: tenths[_Value.protein]!,
          carbs: tenths[_Value.carbs]!,
          fat: tenths[_Value.fat]!,
        )
      : null;

  /// Whether protein, carbs and fat, once all typed right, add up to more
  /// than 100 g.
  bool get macrosOver100g => switch ((
    tenths[_Value.protein],
    tenths[_Value.carbs],
    tenths[_Value.fat],
  )) {
    (final int protein, final int carbs, final int fat) =>
      protein + carbs + fat > maxMacroPer100g,
    _ => false,
  };

  /// Whether the server would take the food.
  bool get valid => switch (per100g) {
    final per100g? => passesOwnFoodChecks(
      nameAr: nameAr,
      nameEn: nameEn,
      per100g: per100g,
      barcode: barcode,
    ),
    null => false,
  };

  static String? _orNone(String text) => text.isEmpty ? null : text;
}

/// The Arabic and English name fields, with the hint that one is enough
/// below them, in the error color when neither is given.
class _Names extends StatelessWidget {
  const _Names({
    required this.nameAr,
    required this.nameEn,
    required this.errors,
    required this.onChanged,
  });

  final TextEditingController nameAr;
  final TextEditingController nameEn;

  /// The draft to show errors for, or null while none show.
  final _Draft? errors;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final noName = errors?.noName ?? false;
    final nameArWrong = errors?.nameArWrong ?? false;
    final nameEnWrong = errors?.nameEnWrong ?? false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _LabeledField(
          fieldKey: 'nameAr',
          label: l10n.nameInArabic,
          controller: nameAr,
          error: noName || nameArWrong,
          errorText: nameArWrong ? l10n.errorFoodName : null,
          onChanged: onChanged,
        ),
        const SizedBox(height: 16),
        _LabeledField(
          fieldKey: 'nameEn',
          label: l10n.nameInEnglish,
          controller: nameEn,
          error: noName || nameEnWrong,
          errorText: nameEnWrong ? l10n.errorFoodName : null,
          onChanged: onChanged,
        ),
        const SizedBox(height: 6),
        Text(
          l10n.namesHint,
          style: theme.textTheme.bodySmall!.copyWith(
            color: noName ? colors.error : colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// A label above a text field, and an error below it when [errorText] is
/// set. [error] marks the label and the field in the error color.
class _LabeledField extends StatelessWidget {
  const _LabeledField({
    required this.fieldKey,
    required this.label,
    required this.controller,
    required this.error,
    required this.errorText,
    required this.onChanged,
    this.keyboardType,
  });

  final String fieldKey;
  final String label;
  final TextEditingController controller;
  final bool error;
  final String? errorText;
  final VoidCallback onChanged;
  final TextInputType? keyboardType;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        Text(
          label,
          style: theme.textTheme.titleSmall!.copyWith(
            color: error ? colors.error : null,
          ),
        ),
        TextField(
          key: ValueKey(fieldKey),
          controller: controller,
          keyboardType: keyboardType,
          decoration: InputDecoration(
            error: error ? const SizedBox.shrink() : null,
          ),
          onChanged: (_) => onChanged(),
        ),
        if (errorText case final text?)
          Text(
            text,
            style: theme.textTheme.bodySmall!.copyWith(color: colors.error),
          ),
      ],
    );
  }
}

class _BarcodeField extends StatelessWidget {
  const _BarcodeField({
    required this.controller,
    required this.error,
    required this.onChanged,
  });

  final TextEditingController controller;
  final bool error;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return _LabeledField(
      fieldKey: 'barcode',
      label: l10n.barcodeOptional,
      controller: controller,
      error: error,
      errorText: error ? l10n.errorBarcode : null,
      keyboardType: TextInputType.number,
      onChanged: onChanged,
    );
  }
}

/// The heading of the values, with the hint to copy them from the label, or
/// when [changing], the note that earlier entries keep their old values.
class _ValuesHeading extends StatelessWidget {
  const _ValuesHeading({required this.changing});

  final bool changing;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 2,
      children: [
        Text(l10n.valuesPer100g, style: theme.textTheme.titleMedium),
        if (changing)
          Row(
            spacing: 8,
            children: [
              Icon(
                Icons.info_outline,
                size: 18,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              Expanded(
                child: Text(
                  l10n.changeKeepsEntries,
                  style: theme.textTheme.bodyMedium!.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          )
        else
          Text(
            l10n.valuesHint,
            style: theme.textTheme.bodySmall!.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}

/// One value per 100 g: its name (or its error) at the start, the number
/// field with its unit at the end, as on the targets form.
class _ValueField extends StatelessWidget {
  const _ValueField({
    required this.value,
    required this.controller,
    required this.error,
    required this.onChanged,
  });

  final _Value value;
  final TextEditingController controller;
  final bool error;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final calories = value == _Value.calories;
    return Row(
      spacing: 16,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2,
            children: [
              Text(
                l10n.targetsFieldLabel(value.name),
                style: theme.textTheme.titleMedium!.copyWith(
                  color: error ? colors.error : null,
                ),
              ),
              if (error)
                Text(
                  calories ? l10n.errorCaloriesPer100g : l10n.errorMacroPer100g,
                  style: theme.textTheme.bodySmall!.copyWith(
                    color: colors.error,
                  ),
                ),
            ],
          ),
        ),
        SizedBox(
          width: 132,
          child: TextField(
            key: ValueKey(value.name),
            controller: controller,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium,
            decoration: InputDecoration(
              suffixText: calories ? l10n.caloriesUnit : l10n.gramsUnit,
              error: error ? const SizedBox.shrink() : null,
            ),
            onChanged: (_) => onChanged(),
          ),
        ),
      ],
    );
  }
}

/// Says protein, carbs and fat add up to more than 100 g.
class _MacrosOver100g extends StatelessWidget {
  const _MacrosOver100g();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      AppLocalizations.of(context)!.errorMacrosOver100g,
      style: theme.textTheme.bodyMedium!.copyWith(
        color: theme.colorScheme.error,
      ),
    );
  }
}
