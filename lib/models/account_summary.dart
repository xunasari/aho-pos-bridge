class AccountSummary {
  final double sales;
  final double expenses;
  final double purchases;
  final double grossProfit;
  final double netProfit;
  final double cashBalance;
  final double supplierDebt;

  const AccountSummary({
    required this.sales,
    required this.expenses,
    required this.purchases,
    required this.grossProfit,
    required this.netProfit,
    required this.cashBalance,
    required this.supplierDebt,
  });
}
