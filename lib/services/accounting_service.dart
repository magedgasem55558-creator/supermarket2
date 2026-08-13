import 'package:drift/drift.dart';

import '../database/app_database.dart';

class AccountingSummary {
  final double totalDebits;
  final double totalCredits;
  final double cash;
  final double receivables;
  final double payables;
  final double inventory;
  final double revenue;
  final double expenses;

  const AccountingSummary({
    required this.totalDebits,
    required this.totalCredits,
    required this.cash,
    required this.receivables,
    required this.payables,
    required this.inventory,
    required this.revenue,
    required this.expenses,
  });

  bool get balanced => (totalDebits - totalCredits).abs() < 0.01;
}

class AccountingService {
  final AppDatabase db;

  AccountingService(this.db);

  static const definitions = [
    ('1000', 'الصندوق', 'asset'),
    ('1010', 'الحساب البنكي', 'asset'),
    ('1100', 'ذمم العملاء', 'asset'),
    ('1200', 'المخزون', 'asset'),
    ('2000', 'ذمم الموردين', 'liability'),
    ('3000', 'رأس المال', 'equity'),
    ('4000', 'إيرادات المبيعات', 'revenue'),
    ('5000', 'تكلفة البضاعة المباعة', 'expense'),
    ('5100', 'المصروفات التشغيلية', 'expense'),
  ];

  Future<void> ensureChart() async {
    for (final definition in definitions) {
      final existing = await db.accountsDao.byCode(definition.$1);
      if (existing == null) {
        await db.accountsDao.insertAccount(
          AccountsCompanion.insert(
            code: definition.$1,
            name: definition.$2,
            type: definition.$3,
          ),
        );
      }
    }
  }

  Future<int> _account(String code) async {
    final account = await db.accountsDao.byCode(code);
    if (account == null) throw Exception('الحساب $code غير موجود');
    return account.id;
  }

  Future<void> _post({
    required String sourceType,
    required int sourceId,
    required String description,
    required DateTime date,
    required List<(String, double, double)> lines,
  }) async {
    if (lines.isEmpty) return;
    final debit = lines.fold<double>(0, (sum, line) => sum + line.$2);
    final credit = lines.fold<double>(0, (sum, line) => sum + line.$3);
    if ((debit - credit).abs() > 0.01)
      throw Exception('القيد غير متوازن: $description');
    final entryId = await db.journalEntriesDao.insertEntry(
      JournalEntriesCompanion.insert(
        entryNumber: 'JE-${DateTime.now().microsecondsSinceEpoch}',
        entryDate: Value(date),
        description: description,
        sourceType: Value(sourceType),
        sourceId: Value(sourceId),
      ),
    );
    for (final line in lines) {
      await db.journalLinesDao.insertLine(
        JournalLinesCompanion.insert(
          entryId: entryId,
          accountId: await _account(line.$1),
          debit: Value(line.$2),
          credit: Value(line.$3),
        ),
      );
    }
  }

  Future<void> rebuild() async {
    await db.transaction(() async {
      await ensureChart();
      await db.journalLinesDao.deleteAll();
      await db.journalEntriesDao.deleteAll();
      final cash = await _account('1000');
      final receivables = await _account('1100');
      final inventory = await _account('1200');
      final payables = await _account('2000');
      final revenue = await _account('4000');
      final cogs = await _account('5000');
      final operating = await _account('5100');
      // Ensure accounts are initialized before any source data is posted.
      cash;
      receivables;
      inventory;
      payables;
      revenue;
      cogs;
      operating;

      for (final sale in await db.salesDao.getCompletedSales()) {
        final saleItems = await db.saleItemsDao.getBySaleId(sale.id);
        final cost = saleItems.fold<double>(
          0,
          (sum, item) => sum + item.purchasePriceAtSale * item.quantity,
        );
        await _post(
          sourceType: 'sale',
          sourceId: sale.id,
          description: 'ترحيل فاتورة بيع ${sale.invoiceNumber}',
          date: sale.saleDate,
          lines: [
            (sale.paymentMethod == 'credit' ? '1100' : '1000', sale.total, 0),
            ('4000', 0, sale.total),
            ('5000', cost, 0),
            ('1200', 0, cost),
          ],
        );
      }
      for (final purchase in await db.purchasesDao.search('')) {
        if (purchase.status == 'cancelled') continue;
        await _post(
          sourceType: 'purchase',
          sourceId: purchase.id,
          description: 'ترحيل فاتورة شراء ${purchase.invoiceNumber}',
          date: purchase.purchaseDate,
          lines: [
            ('1200', purchase.total, 0),
            (
              purchase.paymentMethod == 'credit' ? '2000' : '1000',
              0,
              purchase.total,
            ),
          ],
        );
      }
      for (final expense in await db.expensesDao.getAll()) {
        await _post(
          sourceType: 'expense',
          sourceId: expense.id,
          description: 'ترحيل مصروف ${expense.id}',
          date: expense.expenseDate,
          lines: [('5100', expense.amount, 0), ('1000', 0, expense.amount)],
        );
      }
      for (final returned in await db.returnsDao.search('')) {
        if (returned.status != 'completed') continue;
        if (returned.type == 'sale_return') {
          await _post(
            sourceType: 'sale_return',
            sourceId: returned.id,
            description: 'ترحيل مرتجع بيع ${returned.returnNumber}',
            date: returned.returnDate,
            lines: [('4000', returned.total, 0), ('1000', 0, returned.total)],
          );
        } else {
          await _post(
            sourceType: 'purchase_return',
            sourceId: returned.id,
            description: 'ترحيل مرتجع شراء ${returned.returnNumber}',
            date: returned.returnDate,
            lines: [('1000', returned.total, 0), ('1200', 0, returned.total)],
          );
        }
      }
    });
  }

  Future<void> postManual({
    required String description,
    required String debitCode,
    required String creditCode,
    required double amount,
  }) async {
    if (description.trim().isEmpty) throw Exception('وصف القيد مطلوب');
    if (amount <= 0) throw Exception('قيمة القيد يجب أن تكون أكبر من صفر');
    await ensureChart();
    await _post(
      sourceType: 'manual',
      sourceId: DateTime.now().microsecondsSinceEpoch,
      description: description.trim(),
      date: DateTime.now(),
      lines: [(debitCode, amount, 0), (creditCode, 0, amount)],
    );
  }

  Future<AccountingSummary> summary() async {
    await ensureChart();
    final rows = await db
        .customSelect(
          'SELECT COALESCE(SUM(debit), 0) AS debits, COALESCE(SUM(credit), 0) AS credits FROM journal_lines',
        )
        .getSingle();
    Future<double> accountBalance(String code) async =>
        db.journalLinesDao.balance(await _account(code));
    return AccountingSummary(
      totalDebits: rows.read<double>('debits'),
      totalCredits: rows.read<double>('credits'),
      cash: await accountBalance('1000'),
      receivables: await accountBalance('1100'),
      payables: await accountBalance('2000'),
      inventory: await accountBalance('1200'),
      revenue: await accountBalance('4000').then((value) => -value),
      expenses: await accountBalance('5100'),
    );
  }
}
