// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'GHBot';

  @override
  String get signInTitle => 'Sign in';

  @override
  String get signInBody =>
      'This is a development build. Type a name. The same name brings you back to the same account.';

  @override
  String get signInName => 'Name';

  @override
  String get continueButton => 'Continue';

  @override
  String get profileTitle => 'Your details';

  @override
  String get profileSubtitle => 'We use them to calculate your daily targets.';

  @override
  String get birthMonth => 'Birth month';

  @override
  String get birthYear => 'Birth year';

  @override
  String monthName(String month) {
    String _temp0 = intl.Intl.selectLogic(month, {
      '1': 'January',
      '2': 'February',
      '3': 'March',
      '4': 'April',
      '5': 'May',
      '6': 'June',
      '7': 'July',
      '8': 'August',
      '9': 'September',
      '10': 'October',
      '11': 'November',
      '12': 'December',
      'other': '',
    });
    return '$_temp0';
  }

  @override
  String get sex => 'Sex';

  @override
  String get sexMale => 'Male';

  @override
  String get sexFemale => 'Female';

  @override
  String get sexHint => 'Used only to estimate your energy needs.';

  @override
  String get height => 'Height (cm)';

  @override
  String get weight => 'Weight (kg)';

  @override
  String get activityLevel => 'Activity level';

  @override
  String get activityChoose => 'Choose your level';

  @override
  String activityName(String level) {
    String _temp0 = intl.Intl.selectLogic(level, {
      'sedentary': 'Sedentary',
      'lightly_active': 'Lightly active',
      'moderately_active': 'Moderately active',
      'very_active': 'Very active',
      'extremely_active': 'Extremely active',
      'other': '',
    });
    return '$_temp0';
  }

  @override
  String activityDescription(String level) {
    String _temp0 = intl.Intl.selectLogic(level, {
      'sedentary': 'Desk job, little or no exercise',
      'lightly_active': 'Light exercise 1–3 days/week',
      'moderately_active': 'Training 3–5 days/week',
      'very_active': 'Hard training 6–7 days/week',
      'extremely_active': 'Hard daily training plus a physical job',
      'other': '',
    });
    return '$_temp0';
  }

  @override
  String get activityHint => 'If unsure, pick the lower one.';

  @override
  String get goal => 'Goal';

  @override
  String goalName(String goal) {
    String _temp0 = intl.Intl.selectLogic(goal, {
      'lose': 'Lose',
      'maintain': 'Maintain',
      'gain': 'Gain',
      'other': '',
    });
    return '$_temp0';
  }

  @override
  String get calculateButton => 'Calculate my targets';

  @override
  String get errorChooseOne => 'Choose one.';

  @override
  String get errorHeight => 'Enter a height between 130 and 220 cm.';

  @override
  String get errorWeight => 'Enter a weight between 35 and 250 kg.';

  @override
  String get errorAge => 'Your age must be between 18 and 100.';

  @override
  String get errorCheckDetails => 'Check your details and try again.';

  @override
  String get errorConnection =>
      'Couldn\'t connect. Check your internet and try again.';

  @override
  String get errorGeneral => 'Something went wrong. Try again.';

  @override
  String get retry => 'Retry';

  @override
  String get targetsTitle => 'Your daily targets';

  @override
  String get caloriesPerDay => 'calories a day';

  @override
  String get protein => 'Protein';

  @override
  String get carbs => 'Carbs';

  @override
  String get fat => 'Fat';

  @override
  String get gramsUnit => 'g';

  @override
  String shareOfCalories(String percent) {
    return '$percent% of calories';
  }

  @override
  String get howWeCalculated => 'How we calculated this';

  @override
  String get maintenanceCalories => 'Maintenance calories';

  @override
  String goalRow(String goal) {
    String _temp0 = intl.Intl.selectLogic(goal, {
      'lose': 'Goal: lose weight',
      'maintain': 'Goal: maintain weight',
      'gain': 'Goal: gain weight',
      'other': '',
    });
    return '$_temp0';
  }

  @override
  String goalAdjustment(String goal, String percent) {
    String _temp0 = intl.Intl.selectLogic(goal, {
      'lose': '$percent% less',
      'maintain': 'No change',
      'gain': '$percent% more',
      'other': '',
    });
    return '$_temp0';
  }

  @override
  String get minimumNote =>
      'We\'ve set your target at the safe minimum. For a lower intake, talk to a doctor or dietitian.';

  @override
  String get raisedToMinimum => 'Raised to the safe minimum';

  @override
  String get customBadge => 'Custom';

  @override
  String customTargetsNote(String calories) {
    return 'You set these targets yourself, so they don\'t change when you edit your info. Your recommended target is now $calories calories.';
  }

  @override
  String get backToRecommended => 'Back to recommended';

  @override
  String get resetTitle => 'Go back to your recommended targets?';

  @override
  String resetBody(String calories, String protein, String carbs, String fat) {
    return 'Your custom targets will be removed, and your targets will go back to $calories kcal: protein $protein g, carbs $carbs g, fat $fat g.';
  }

  @override
  String get macrosAdjustedNote =>
      'Your custom calories are below the safe minimum, so we raised them to it and adjusted your protein, carbs and fat. For a lower intake, talk to a doctor or dietitian.';

  @override
  String get howWeCalculatedRecommended =>
      'How we calculated your recommended targets';

  @override
  String get editTargets => 'Edit targets';

  @override
  String targetsFieldLabel(String field) {
    String _temp0 = intl.Intl.selectLogic(field, {
      'calories': 'Calories',
      'protein': 'Protein',
      'carbs': 'Carbs',
      'fat': 'Fat',
      'other': '',
    });
    return '$_temp0';
  }

  @override
  String recommendedValue(String field, String value) {
    String _temp0 = intl.Intl.selectLogic(field, {
      'calories': 'Recommended: $value kcal',
      'other': 'Recommended: $value g',
    });
    return '$_temp0';
  }

  @override
  String macroCaloriesLine(String calories) {
    return 'Protein, carbs and fat give $calories kcal.';
  }

  @override
  String macrosTooFar(String calories, String difference) {
    return 'Protein, carbs and fat give $calories kcal, $difference away from your calories. Bring the numbers closer, to under 100 kcal apart.';
  }

  @override
  String get saveNeedsInternet => 'Saving needs an internet connection';

  @override
  String macrosApartTitle(String difference) {
    return 'The numbers are $difference kcal apart';
  }

  @override
  String macrosApartBody(String calories, String macroCalories) {
    return 'You entered $calories kcal, but protein, carbs and fat give $macroCalories kcal. You can fix the numbers or save them as they are.';
  }

  @override
  String get keepNumbers => 'Save as they are';

  @override
  String get fixNumbers => 'Fix the numbers';

  @override
  String get errorCaloriesRange => 'Enter a whole number up to 6000';

  @override
  String errorGramsRange(String max) {
    return 'Enter a whole number from 0 to $max';
  }

  @override
  String errorBelowMinimum(String minimum) {
    return 'The safe minimum is $minimum kcal';
  }

  @override
  String get editMyInfo => 'Edit my info';

  @override
  String get ageWarning =>
      'Our calorie estimates were tested on adults up to age 78, so they may be less accurate for you. Please check with your doctor before starting a new diet or training plan.';

  @override
  String get understandButton => 'I understand';

  @override
  String searchTitle(String meal) {
    return 'Add to $meal';
  }

  @override
  String get searchHint => 'Search for a food in Arabic or English';

  @override
  String get clearSearch => 'Clear search';

  @override
  String get recentlyLogged => 'Recently logged';

  @override
  String get per100g => 'per 100 g';

  @override
  String get caloriesUnit => 'kcal';

  @override
  String get searchOffline =>
      'Couldn\'t connect, so only foods you\'ve logged before and your own foods show here. Finding other foods needs a connection.';

  @override
  String get ownFoodBadge => 'Yours';

  @override
  String get newFood => 'New food';

  @override
  String get editFood => 'Change food';

  @override
  String get changeKeepsEntries =>
      'What you logged before with this food keeps its old values.';

  @override
  String get deleteFoodBody =>
      'This food won\'t show in search or when you scan a barcode. What you logged with it stays in your diary as it is. This can\'t be undone.';

  @override
  String get changeFoodTooltip => 'Change';

  @override
  String get nameInArabic => 'Name in Arabic';

  @override
  String get nameInEnglish => 'Name in English';

  @override
  String get namesHint => 'Enter at least one name, in Arabic or English.';

  @override
  String get errorFoodName => 'Enter a name of up to 80 characters.';

  @override
  String get barcodeOptional => 'Barcode (optional)';

  @override
  String get errorBarcode => 'Enter 8 to 14 digits, or leave it empty.';

  @override
  String get valuesPer100g => 'Values per 100 g';

  @override
  String get valuesHint => 'Copy them from the product label.';

  @override
  String get errorCaloriesPer100g => 'Enter 0 to 900, with at most 1 decimal.';

  @override
  String get errorMacroPer100g => 'Enter 0 to 100, with at most 1 decimal.';

  @override
  String get errorMacrosOver100g =>
      'Protein, carbs and fat can\'t add up to more than 100 g in 100 g of food.';

  @override
  String noResultsTitle(String query) {
    return 'No results for “$query”';
  }

  @override
  String get noResultsBody =>
      'Try another name, or type it in Arabic. If we don\'t have it, add it with its values per 100 g and log it right away.';

  @override
  String get cantFindIt => 'Can\'t find what you\'re looking for?';

  @override
  String get addOwnFood => 'Add your food';

  @override
  String get scanBarcode => 'Scan a barcode';

  @override
  String get scanTitle => 'Scan barcode';

  @override
  String get scanHint => 'Point the camera at the barcode on the package';

  @override
  String get scanAutomatic => 'It\'s read automatically.';

  @override
  String get searchByName => 'Search by name';

  @override
  String get scannedCode => 'Scanned code';

  @override
  String get barcodeNotFoundTitle => 'We couldn\'t find this code';

  @override
  String get barcodeNotFoundBody =>
      'This product isn\'t among our foods yet. Add it as your own food with the values on the package, and the next scan will find it.';

  @override
  String get lookupFailedNote => 'Couldn\'t connect.';

  @override
  String get lookupFailedTitle => 'Couldn\'t check this code';

  @override
  String get lookupFailedBody =>
      'This code isn\'t among the foods saved on your phone, and looking it up among the other foods needs internet. Add it as your own food now, or scan it again when you\'re back online.';

  @override
  String get lookupFailedHint =>
      'Offline, search covers your own foods and the ones you\'ve logged before.';

  @override
  String get cameraDeniedTitle => 'We need the camera to scan';

  @override
  String get cameraDeniedBody =>
      'To allow it, open your phone\'s settings, then Apps, GHBot, Permissions, Camera. You can also add the food yourself or search for it by name.';

  @override
  String get cameraFailedTitle => 'The camera couldn\'t start';

  @override
  String get cameraFailedBody =>
      'Scanning needs a working camera. You can add the food yourself or search for it by name.';

  @override
  String mealName(String meal) {
    String _temp0 = intl.Intl.selectLogic(meal, {
      'breakfast': 'Breakfast',
      'lunch': 'Lunch',
      'dinner': 'Dinner',
      'other': '',
    });
    return '$_temp0';
  }

  @override
  String unitName(String unit, num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'pieces',
      one: 'piece',
    );
    String _temp1 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'small pieces',
      one: 'small piece',
    );
    String _temp2 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'medium pieces',
      one: 'medium piece',
    );
    String _temp3 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'large pieces',
      one: 'large piece',
    );
    String _temp4 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'slices',
      one: 'slice',
    );
    String _temp5 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'cups',
      one: 'cup',
    );
    String _temp6 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'glasses',
      one: 'glass',
    );
    String _temp7 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'small cups',
      one: 'small cup',
    );
    String _temp8 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'tablespoons',
      one: 'tablespoon',
    );
    String _temp9 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'teaspoons',
      one: 'teaspoon',
    );
    String _temp10 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'servings',
      one: 'serving',
    );
    String _temp11 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'plates',
      one: 'plate',
    );
    String _temp12 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'bowls',
      one: 'bowl',
    );
    String _temp13 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ladles',
      one: 'ladle',
    );
    String _temp14 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'loaves',
      one: 'loaf',
    );
    String _temp15 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'sandwiches',
      one: 'sandwich',
    );
    String _temp16 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'skewers',
      one: 'skewer',
    );
    String _temp17 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'handfuls',
      one: 'handful',
    );
    String _temp18 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'scoops',
      one: 'scoop',
    );
    String _temp19 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'bars',
      one: 'bar',
    );
    String _temp20 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'packets',
      one: 'packet',
    );
    String _temp21 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'cans',
      one: 'can',
    );
    String _temp22 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'bottles',
      one: 'bottle',
    );
    String _temp23 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'cloves',
      one: 'clove',
    );
    String _temp24 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'bunches',
      one: 'bunch',
    );
    String _temp25 = intl.Intl.selectLogic(unit, {
      'piece': '$_temp0',
      'piece_small': '$_temp1',
      'piece_medium': '$_temp2',
      'piece_large': '$_temp3',
      'slice': '$_temp4',
      'cup': '$_temp5',
      'glass': '$_temp6',
      'small_cup': '$_temp7',
      'tablespoon': '$_temp8',
      'teaspoon': '$_temp9',
      'serving': '$_temp10',
      'plate': '$_temp11',
      'bowl': '$_temp12',
      'ladle': '$_temp13',
      'loaf': '$_temp14',
      'sandwich': '$_temp15',
      'skewer': '$_temp16',
      'handful': '$_temp17',
      'scoop': '$_temp18',
      'bar': '$_temp19',
      'packet': '$_temp20',
      'can': '$_temp21',
      'bottle': '$_temp22',
      'clove': '$_temp23',
      'bunch': '$_temp24',
      'ml': 'ml',
      'other': '',
    });
    return '$_temp25';
  }

  @override
  String get unitGramsChip => 'grams';

  @override
  String get unitMlChip => 'millilitres';

  @override
  String caloriesPer100g(String calories) {
    return '$calories kcal per 100 g';
  }

  @override
  String get amount => 'Amount';

  @override
  String get unit => 'Unit';

  @override
  String entryInUnit(String count, String unit, String grams) {
    return '$count $unit · $grams';
  }

  @override
  String unitWeightHint(String unit, String grams) {
    return '1 $unit = $grams g';
  }

  @override
  String mlWeightHint(String ml, String grams) {
    return '$ml ml ≈ $grams g';
  }

  @override
  String get less => 'Less';

  @override
  String get more => 'More';

  @override
  String get meal => 'Meal';

  @override
  String logButton(String meal) {
    return 'Add to $meal';
  }

  @override
  String get errorGrams =>
      'Enter an amount above 0 and up to 5000 g, with at most 1 decimal.';

  @override
  String get errorCount =>
      'Enter an amount above 0, with at most 2 decimals. Its weight, rounded to 0.1 g, must be 0.1 to 5000 g.';

  @override
  String get today => 'Today';

  @override
  String get yesterday => 'Yesterday';

  @override
  String get previousDay => 'Previous day';

  @override
  String get nextDay => 'Next day';

  @override
  String get backToToday => 'Back to today';

  @override
  String weekdayName(String weekday) {
    String _temp0 = intl.Intl.selectLogic(weekday, {
      '1': 'Monday',
      '2': 'Tuesday',
      '3': 'Wednesday',
      '4': 'Thursday',
      '5': 'Friday',
      '6': 'Saturday',
      '7': 'Sunday',
      'other': '',
    });
    return '$_temp0';
  }

  @override
  String diaryDate(String weekday, String day, String month) {
    return '$weekday, $month $day';
  }

  @override
  String get caloriesLeft => 'kcal left';

  @override
  String get caloriesOver => 'kcal over your target';

  @override
  String eatenOfTarget(String eaten, String target) {
    return 'You\'ve eaten $eaten of $target kcal';
  }

  @override
  String get targetsButton => 'Targets';

  @override
  String macroOfTarget(String target) {
    return 'of $target g';
  }

  @override
  String get noEntries => 'Nothing logged yet.';

  @override
  String get addFood => 'Add food';

  @override
  String get addMeal => 'Add meal';

  @override
  String get extraMealName => 'Meal name';

  @override
  String get extraMealHint =>
      'The meal stays on your day once you add its first food.';

  @override
  String get errorMealName => 'Enter a name of 1 to 40 characters.';

  @override
  String get cancel => 'Cancel';

  @override
  String get save => 'Save';

  @override
  String get delete => 'Delete';

  @override
  String deleteConfirmationTitle(String food) {
    return 'Delete $food?';
  }

  @override
  String deleteEntryBody(String meal, String date, String calories) {
    return 'It will be removed from $meal on $date, and $calories kcal will come off the day\'s total. This can\'t be undone.';
  }

  @override
  String waitingToSync(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count entries are waiting to sync. They\'ll be sent when you\'re connected.',
      one:
          '1 entry is waiting to sync. It will be sent when you\'re connected.',
    );
    return '$_temp0';
  }

  @override
  String get waitingToSyncEntry => 'Waiting to sync';

  @override
  String refusedNote(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count entries weren\'t saved on the server. Tap each one to fix it.',
      one: '1 entry wasn\'t saved on the server. Tap it to fix it.',
    );
    return '$_temp0';
  }

  @override
  String get entryRefused => 'Not accepted. Tap to fix it.';

  @override
  String get entryRefusedAlert =>
      'The server didn\'t accept this entry, so it\'s saved only on your phone. Change it or delete it.';

  @override
  String get entryDate => 'Date';

  @override
  String get moveToAnotherDay => 'Move to another day';

  @override
  String moveStaysInMeal(String meal) {
    return 'It stays in $meal on the day you choose.';
  }

  @override
  String get otherDate => 'Another date…';
}
