import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/api_failure.dart';
import '../core/database.dart';
import '../food_log/entry.dart';
import '../l10n/app_localizations.dart';
import 'barcode_scan_screen.dart';
import 'food.dart';
import 'foods_api.dart';
import 'own_food_form_screen.dart';

/// What a search found for [query]. [offline] when the server couldn't be
/// reached and [foods] come from the phone; [failed] for any other failure.
typedef _Results = ({
  String query,
  List<Food> foods,
  bool offline,
  bool failed,
});

/// Finds a food to log. Before typing, it shows the recently logged foods.
/// Online, it searches the server about 300 ms after typing stops, and adds
/// the own foods the server doesn't have yet; without a connection, it
/// filters the foods kept on the phone. The last results
/// stay until the next ones arrive. Below the results, or in place of them,
/// "Add your food" opens the form for an own food; once saved, it is the
/// food chosen, at 100 g. The scan button at the end of the field opens the
/// barcode scanner; the food it finds is chosen like a tapped result.
class FoodSearchScreen extends StatefulWidget {
  const FoodSearchScreen({
    super.key,
    required this.title,
    required this.database,
    required this.foodsApi,
    required this.onChosen,
    this.camera = scannerCamera,
  });

  final String title;
  final AppDatabase database;
  final FoodsApi foodsApi;

  /// The camera the scanner reads with.
  final BarcodeCamera camera;

  /// Called with the chosen food and the amount to start with, by
  /// [startAmount] (decision 39).
  final void Function(Food food, EntryAmount start) onChosen;

  @override
  State<FoodSearchScreen> createState() => _FoodSearchScreenState();
}

class _FoodSearchScreenState extends State<FoodSearchScreen> {
  final _text = TextEditingController();
  late final _recentFoods = widget.database.watchRecentFoods();
  Timer? _waitForTyping;
  _Results? _results;

  /// Set while the last amount of a chosen food is looked up, so a second
  /// tap can't choose a food as well.
  var _choosing = false;

  /// Each change of the text takes a number. Only the answer for the latest
  /// number is shown, so an older search that answers late is dropped.
  int _latest = 0;

  @override
  void dispose() {
    _waitForTyping?.cancel();
    _text.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    _waitForTyping?.cancel();
    final number = ++_latest;
    final query = text.trim();
    if (query.isEmpty) {
      setState(() => _results = null);
      return;
    }
    setState(() {});
    _waitForTyping = Timer(
      const Duration(milliseconds: 300),
      () => _search(query, number),
    );
  }

  Future<void> _search(String query, int number) async {
    var offline = false;
    var failed = false;
    var foods = const <Food>[];
    try {
      foods = _withWaitingOwnFoods(
        await widget.foodsApi.search(query),
        await widget.database.searchStoredFoods(query),
      );
    } on ConnectionFailure {
      offline = true;
      foods = await widget.database.searchStoredFoods(query);
    } on ApiFailure {
      failed = true;
    }
    if (!mounted || number != _latest) return;
    setState(
      () => _results = (
        query: query,
        foods: foods,
        offline: offline,
        failed: failed,
      ),
    );
  }

  /// The server's [found] foods, after the matching [stored] own foods with a
  /// change the server hasn't confirmed, refused or not: the server doesn't
  /// have that change, or the food at all. The phone's copy replaces the
  /// server's, and own foods stay first.
  List<Food> _withWaitingOwnFoods(List<Food> found, List<Food> stored) {
    final waiting = [
      for (final food in stored)
        if (food.revision > food.sentRevision) food,
    ];
    final waitingIds = {for (final food in waiting) food.id};
    return [
      ...waiting,
      for (final food in found)
        if (!waitingIds.contains(food.id)) food,
    ];
  }

  void _clear() {
    _text.clear();
    _onChanged('');
  }

  /// Passes [food] on with its start amount. A recent food brings the amount
  /// it was last logged with; for any other the phone looks it up. Nothing
  /// is passed on if the screen was covered or closed meanwhile.
  Future<void> _choose(Food food, {EntryAmount? recentAmount}) async {
    if (_choosing) return;
    _choosing = true;
    try {
      final last = recentAmount ?? await widget.database.lastAmount(food.id);
      if (!mounted || !ModalRoute.of(context)!.isCurrent) return;
      widget.onChosen(
        food,
        startAmount(food, last: last, recent: recentAmount != null),
      );
    } finally {
      _choosing = false;
    }
  }

  /// Opens the scanner and chooses the food it closes with, if any.
  Future<void> _scan() async {
    final food = await Navigator.push<Food>(
      context,
      MaterialPageRoute(
        builder: (_) => BarcodeScanScreen(
          database: widget.database,
          foodsApi: widget.foodsApi,
          camera: widget.camera,
        ),
      ),
    );
    if (food != null && mounted) await _choose(food);
  }

  /// Opens the form, starting with the text typed now as the name, and
  /// chooses the food it saved.
  Future<void> _addOwnFood() async {
    final name = _text.text.trim();
    final food = await Navigator.push<Food>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            OwnFoodFormScreen(database: widget.database, name: name),
      ),
    );
    if (food != null && mounted) {
      widget.onChosen(food, const EntryAmount.grams(1000));
    }
  }

  @override
  Widget build(BuildContext context) {
    final results = _results;
    final typed = _text.text.trim().isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          if (results != null && results.offline) const _OfflineNote(),
          _SearchField(
            controller: _text,
            onChanged: _onChanged,
            onClear: _clear,
            onScan: _scan,
          ),
          const SizedBox(height: 12),
          if (!typed)
            _RecentFoods(
              foods: _recentFoods,
              onChosen: (food, amount) => _choose(food, recentAmount: amount),
            )
          else if (results == null)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (results.failed)
            const _SearchFailed()
          else if (results.foods.isEmpty)
            _NoResults(query: results.query, onAdd: _addOwnFood)
          else ...[
            _FoundFoods(foods: results.foods, onChosen: _choose),
            _AddBelowResults(onAdd: _addOwnFood),
          ],
        ],
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.onChanged,
    required this.onClear,
    required this.onScan,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;
  final VoidCallback onScan;

  /// The server takes queries of up to 100 characters.
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return TextField(
      controller: controller,
      autofocus: true,
      textInputAction: TextInputAction.search,
      inputFormatters: [LengthLimitingTextInputFormatter(100)],
      onChanged: onChanged,
      decoration: InputDecoration(
        hintText: l10n.searchHint,
        prefixIcon: const Icon(Icons.search),
        suffixIcon: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (controller.text.isNotEmpty)
              IconButton(
                tooltip: l10n.clearSearch,
                icon: const Icon(Icons.close),
                onPressed: onClear,
              ),
            IconButton(
              tooltip: l10n.scanBarcode,
              icon: const Icon(Icons.barcode_reader),
              onPressed: onScan,
            ),
          ],
        ),
      ),
    );
  }
}

/// Says the results come from the phone, and that other foods need a
/// connection (decision 20).
class _OfflineNote extends StatelessWidget {
  const _OfflineNote();

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: 12),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            spacing: 10,
            children: [
              Icon(Icons.wifi_off, color: muted),
              Expanded(
                child: Text(
                  AppLocalizations.of(context)!.searchOffline,
                  style: Theme.of(context).textTheme.bodyMedium!
                      .copyWith(color: muted),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The foods logged most recently, each with the amount it was last logged
/// with. Nothing shows before the first entry.
class _RecentFoods extends StatelessWidget {
  const _RecentFoods({required this.foods, required this.onChosen});

  final Stream<List<({Food food, EntryAmount amount, int calories})>> foods;
  final void Function(Food food, EntryAmount amount) onChosen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return StreamBuilder(
      stream: foods,
      builder: (context, snapshot) {
        final recent = snapshot.data ?? const [];
        if (recent.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            Text(
              l10n.recentlyLogged,
              style: theme.textTheme.titleSmall!.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            _FoodList(
              tiles: [
                for (final (:food, :amount, :calories) in recent)
                  _FoodTile(
                    food: food,
                    detail: '${formatTenths(amount.grams)} ${l10n.gramsUnit}',
                    calories: calories,
                    onTap: () => onChosen(food, amount),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// The search results, with their calories per 100 g.
class _FoundFoods extends StatelessWidget {
  const _FoundFoods({required this.foods, required this.onChosen});

  final List<Food> foods;
  final void Function(Food food) onChosen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return _FoodList(
      tiles: [
        for (final food in foods)
          _FoodTile(
            food: food,
            detail: l10n.per100g,
            calories: food.per100g.calories,
            onTap: () => onChosen(food),
          ),
      ],
    );
  }
}

class _FoodList extends StatelessWidget {
  const _FoodList({required this.tiles});

  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(children: tiles),
      ),
    );
  }
}

/// A food's name, a detail line, and calories in tenths. The trainee's own
/// food has a badge by its name, and one the server refused is tinted, as
/// in the diary.
class _FoodTile extends StatelessWidget {
  const _FoodTile({
    required this.food,
    required this.detail,
    required this.calories,
    required this.onTap,
  });

  final Food food;
  final String detail;
  final int calories;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final name = Text(food.name(Localizations.localeOf(context).languageCode));
    final tile = ListTile(
      tileColor: food.refused ? theme.colorScheme.errorContainer : null,
      shape: food.refused
          ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))
          : null,
      contentPadding: food.refused
          ? const EdgeInsets.symmetric(horizontal: 10)
          : null,
      title: food.own
          ? Row(
              spacing: 8,
              children: [
                Flexible(child: name),
                const _OwnFoodBadge(),
              ],
            )
          : name,
      subtitle: Text(detail),
      trailing: Text.rich(
        TextSpan(
          text: '${roundTenths(calories)}',
          style: theme.textTheme.titleSmall,
          children: [
            TextSpan(
              text: ' ${l10n.caloriesUnit}',
              style: theme.textTheme.bodySmall!.copyWith(color: muted),
            ),
          ],
        ),
      ),
      onTap: onTap,
    );
    return food.refused
        ? Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: tile,
          )
        : tile;
  }
}

/// The "Yours" pill beside an own food's name.
class _OwnFoodBadge extends StatelessWidget {
  const _OwnFoodBadge();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: theme.colorScheme.primary,
        shape: const StadiumBorder(),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Text(
          AppLocalizations.of(context)!.ownFoodBadge,
          style: theme.textTheme.labelMedium!.copyWith(
            color: theme.colorScheme.onPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

/// Says nothing matched [query], and offers to add the food.
class _NoResults extends StatelessWidget {
  const _NoResults({required this.query, required this.onAdd});

  final String query;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 60, 20, 0),
      child: Column(
        spacing: 12,
        children: [
          CircleAvatar(
            radius: 36,
            backgroundColor: theme.colorScheme.surfaceContainerHighest,
            child: Icon(Icons.search_off, size: 32, color: muted),
          ),
          Text(
            l10n.noResultsTitle(query),
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge,
          ),
          Text(
            l10n.noResultsBody,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge!.copyWith(color: muted),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(top: 12),
            child: FilledButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add),
              label: Text(l10n.addOwnFood),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Can't find what you're looking for?" and the button that adds a food,
/// below the results.
class _AddBelowResults extends StatelessWidget {
  const _AddBelowResults({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 4, top: 8),
      child: Row(
        spacing: 8,
        children: [
          Expanded(
            child: Text(
              l10n.cantFindIt,
              style: theme.textTheme.bodyMedium!.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          TextButton.icon(
            onPressed: onAdd,
            icon: const Icon(Icons.add),
            label: Text(l10n.addOwnFood),
          ),
        ],
      ),
    );
  }
}

class _SearchFailed extends StatelessWidget {
  const _SearchFailed();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Text(
        AppLocalizations.of(context)!.errorGeneral,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.titleMedium,
      ),
    );
  }
}
