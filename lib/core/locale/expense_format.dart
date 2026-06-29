import '../../l10n/app_localizations.dart';

class ExpenseFormat {
  const ExpenseFormat._();

  static String categoryName(AppLocalizations l10n, String id) {
    switch (id) {
      case 'food':
        return l10n.expenseCategoryFood;
      case 'transport':
        return l10n.expenseCategoryTransport;
      case 'shopping':
        return l10n.expenseCategoryShopping;
      case 'housing':
        return l10n.expenseCategoryHousing;
      case 'entertain':
        return l10n.expenseCategoryEntertainment;
      case 'health':
        return l10n.expenseCategoryHealth;
      case 'education':
        return l10n.expenseCategoryEducation;
      case 'travel':
        return l10n.expenseCategoryTravel;
      case 'utilities':
        return l10n.expenseCategoryUtilities;
      case 'salary':
        return l10n.expenseCategorySalary;
      case 'investment':
        return l10n.expenseCategoryInvestment;
      default:
        return l10n.expenseCategoryOther;
    }
  }
}
