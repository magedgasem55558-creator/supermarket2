import 'package:drift/drift.dart';

import '../database/app_database.dart';

class AccountingSummary {
  final double totalDebits;
  final double totalCredits;

  /// الأصول
  final double cash;
  final double receivables;
  final double inventory;

  /// الخصوم
  final double payables;

  /// الإيرادات والمصروفات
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

  /// هل ميزان المراجعة متوازن؟
  bool get balanced =>
      (totalDebits - totalCredits).abs() < 0.01;

  /// الربح المحاسبي قبل أي بنود أخرى غير ممثلة هنا.
  double get profit => revenue - expenses;

  /// الفرق بين المدين والدائن.
  double get difference =>
      totalDebits - totalCredits;
}

class AccountingService {
  final AppDatabase db;

  AccountingService(this.db);

  // ============================================================
  // دليل الحسابات الأساسي
  // ============================================================

  static const definitions = [
    (
      '1000',
      'الصندوق',
      'asset',
    ),
    (
      '1010',
      'الحساب البنكي',
      'asset',
    ),
    (
      '1100',
      'ذمم العملاء',
      'asset',
    ),
    (
      '1200',
      'المخزون',
      'asset',
    ),
    (
      '2000',
      'ذمم الموردين',
      'liability',
    ),
    (
      '3000',
      'رأس المال',
      'equity',
    ),
    (
      '4000',
      'إيرادات المبيعات',
      'revenue',
    ),
    (
      '5000',
      'تكلفة البضاعة المباعة',
      'expense',
    ),
    (
      '5100',
      'المصروفات التشغيلية',
      'expense',
    ),
  ];

  // ============================================================
  // تهيئة دليل الحسابات
  // ============================================================

  Future<void> ensureChart() async {
    for (final definition in definitions) {
      final code = definition.$1;
      final name = definition.$2;
      final type = definition.$3;

      final existing =
          await db.accountsDao.byCode(code);

      if (existing == null) {
        await db.accountsDao.insertAccount(
          AccountsCompanion.insert(
            code: code,
            name: name,
            type: type,
          ),
        );
      }
    }
  }

  // ============================================================
  // الحصول على رقم الحساب
  // ============================================================

  Future<int> _account(String code) async {
    final account =
        await db.accountsDao.byCode(code);

    if (account == null) {
      throw Exception(
        'الحساب $code غير موجود في دليل الحسابات',
      );
    }

    return account.id;
  }

  // ============================================================
  // إنشاء قيد محاسبي
  // ============================================================

  Future<void> _post({
    required String sourceType,
    required int sourceId,
    required String description,
    required DateTime date,
    required List<(String, double, double)> lines,
  }) async {
    if (lines.isEmpty) {
      return;
    }

    double totalDebit = 0;
    double totalCredit = 0;

    for (final line in lines) {
      final debit = line.$2;
      final credit = line.$3;

      if (debit < 0 || credit < 0) {
        throw Exception(
          'لا يمكن أن يحتوي القيد على قيمة سالبة',
        );
      }

      if (debit == 0 && credit == 0) {
        continue;
      }

      if (debit > 0 && credit > 0) {
        throw Exception(
          'السطر المحاسبي لا يمكن أن يكون مدينًا ودائنًا في نفس الوقت',
        );
      }

      totalDebit += debit;
      totalCredit += credit;
    }

    if ((totalDebit - totalCredit).abs() > 0.01) {
      throw Exception(
        'القيد غير متوازن: $description '
        '(مدين: $totalDebit، دائن: $totalCredit)',
      );
    }

    if (totalDebit <= 0) {
      throw Exception(
        'لا يمكن إنشاء قيد بقيمة صفر',
      );
    }

    final entryNumber =
        'JE-${DateTime.now().microsecondsSinceEpoch}';

    final entryId =
        await db.journalEntriesDao.insertEntry(
      JournalEntriesCompanion.insert(
        entryNumber: entryNumber,
        entryDate: Value(date),
        description: description,
        sourceType: Value(sourceType),
        sourceId: Value(sourceId),
      ),
    );

    for (final line in lines) {
      final accountCode = line.$1;
      final debit = line.$2;
      final credit = line.$3;

      if (debit == 0 && credit == 0) {
        continue;
      }

      final accountId =
          await _account(accountCode);

      await db.journalLinesDao.insertLine(
        JournalLinesCompanion.insert(
          entryId: entryId,
          accountId: accountId,
          debit: Value(debit),
          credit: Value(credit),
        ),
      );
    }
  }

  // ============================================================
  // إعادة بناء المحاسبة بالكامل
  // ============================================================

  Future<void> rebuild() async {
    await db.transaction(() async {
      // ----------------------------------------------------------
      // 1. التأكد من وجود دليل الحسابات
      // ----------------------------------------------------------

      await ensureChart();

      // ----------------------------------------------------------
      // 2. حذف القيود القديمة
      // ----------------------------------------------------------

      await db.journalLinesDao.deleteAll();
      await db.journalEntriesDao.deleteAll();

      // ----------------------------------------------------------
      // 3. المبيعات
      // ----------------------------------------------------------

      final sales =
          await db.salesDao.getCompletedSales();

      for (final sale in sales) {
        final saleItems =
            await db.saleItemsDao.getBySaleId(
          sale.id,
        );

        // حساب تكلفة البضاعة المباعة
        final cost =
            saleItems.fold<double>(
          0,
          (sum, item) =>
              sum +
              (item.purchasePriceAtSale *
                  item.quantity),
        );

        final paymentAccount =
            sale.paymentMethod == 'credit'
                ? '1100'
                : '1000';

        final lines =
            <(String, double, double)>[
          // النقد أو ذمم العميل
          (
            paymentAccount,
            sale.total,
            0,
          ),

          // الإيرادات
          (
            '4000',
            0,
            sale.total,
          ),
        ];

        // --------------------------------------------------------
        // تكلفة البضاعة المباعة
        // --------------------------------------------------------

        if (cost > 0) {
          lines.add(
            (
              '5000',
              cost,
              0,
            ),
          );

          lines.add(
            (
              '1200',
              0,
              cost,
            ),
          );
        }

        await _post(
          sourceType: 'sale',
          sourceId: sale.id,
          description:
              'ترحيل فاتورة بيع ${sale.invoiceNumber}',
          date: sale.saleDate,
          lines: lines,
        );
      }

      // ----------------------------------------------------------
      // 4. المشتريات
      // ----------------------------------------------------------

      final purchases =
          await db.purchasesDao.search('');

      for (final purchase in purchases) {
        if (purchase.status == 'cancelled') {
          continue;
        }

        final paymentAccount =
            purchase.paymentMethod == 'credit'
                ? '2000'
                : '1000';

        await _post(
          sourceType: 'purchase',
          sourceId: purchase.id,
          description:
              'ترحيل فاتورة شراء ${purchase.invoiceNumber}',
          date: purchase.purchaseDate,
          lines: [
            // زيادة المخزون
            (
              '1200',
              purchase.total,
              0,
            ),

            // الصندوق أو ذمم الموردين
            (
              paymentAccount,
              0,
              purchase.total,
            ),
          ],
        );
      }

      // ----------------------------------------------------------
      // 5. المصروفات
      // ----------------------------------------------------------

      final expenses =
          await db.expensesDao.getAll();

      for (final expense in expenses) {
        if (expense.amount <= 0) {
          continue;
        }

        await _post(
          sourceType: 'expense',
          sourceId: expense.id,
          description:
              'ترحيل مصروف ${expense.id}',
          date: expense.expenseDate,
          lines: [
            // المصروف
            (
              '5100',
              expense.amount,
              0,
            ),

            // الدفع من الصندوق
            (
              '1000',
              0,
              expense.amount,
            ),
          ],
        );
      }

      // ----------------------------------------------------------
      // 6. المرتجعات
      // ----------------------------------------------------------

      final returns =
          await db.returnsDao.search('');

      for (final returned in returns) {
        if (returned.status != 'completed') {
          continue;
        }

        if (returned.total <= 0) {
          continue;
        }

        // --------------------------------------------------------
        // مرتجع بيع
        // --------------------------------------------------------

        if (returned.type == 'sale_return') {
          await _post(
            sourceType: 'sale_return',
            sourceId: returned.id,
            description:
                'ترحيل مرتجع بيع ${returned.returnNumber}',
            date: returned.returnDate,
            lines: [
              // عكس الإيراد
              (
                '4000',
                returned.total,
                0,
              ),

              // افتراض رد المبلغ من الصندوق
              (
                '1000',
                0,
                returned.total,
              ),
            ],
          );
        }

        // --------------------------------------------------------
        // مرتجع شراء
        // --------------------------------------------------------

        else {
          await _post(
            sourceType: 'purchase_return',
            sourceId: returned.id,
            description:
                'ترحيل مرتجع شراء ${returned.returnNumber}',
            date: returned.returnDate,
            lines: [
              // استرداد قيمة الشراء
              (
                '1000',
                returned.total,
                0,
              ),

              // تخفيض المخزون
              (
                '1200',
                0,
                returned.total,
              ),
            ],
          );
        }
      }
    });
  }

  // ============================================================
  // قيد يدوي
  // ============================================================

  Future<void> postManual({
    required String description,
    required String debitCode,
    required String creditCode,
    required double amount,
  }) async {
    final cleanDescription =
        description.trim();

    if (cleanDescription.isEmpty) {
      throw Exception(
        'وصف القيد مطلوب',
      );
    }

    if (amount <= 0) {
      throw Exception(
        'قيمة القيد يجب أن تكون أكبر من صفر',
      );
    }

    if (debitCode == creditCode) {
      throw Exception(
        'لا يمكن أن يكون الحساب المدين والدائن متطابقين',
      );
    }

    await ensureChart();

    await _post(
      sourceType: 'manual',
      sourceId:
          DateTime.now().microsecondsSinceEpoch,
      description: cleanDescription,
      date: DateTime.now(),
      lines: [
        (
          debitCode,
          amount,
          0,
        ),
        (
          creditCode,
          0,
          amount,
        ),
      ],
    );
  }

  // ============================================================
  // ملخص الحسابات الحقيقي
  // ============================================================

  Future<AccountingSummary> summary() async {
    await ensureChart();

    // ----------------------------------------------------------
    // جلب الحسابات مرة واحدة
    // ----------------------------------------------------------

    final accounts =
        await db.accountsDao.getAll();

    final accountIds = <String, int>{
      for (final account in accounts)
        account.code: account.id,
    };

    int getAccountId(String code) {
      final id = accountIds[code];

      if (id == null) {
        throw Exception(
          'الحساب $code غير موجود',
        );
      }

      return id;
    }

    // ----------------------------------------------------------
    // جلب جميع الأرصدة باستعلام واحد
    // ----------------------------------------------------------

    final balances =
        await db.journalLinesDao.balances();

    double rawBalance(String code) {
      return balances[
            getAccountId(code),
          ] ??
          0.0;
    }

    // ----------------------------------------------------------
    // إجمالي المدين والدائن
    // ----------------------------------------------------------

    final totals =
        await db.journalLinesDao.totals();

    final totalDebits = totals.$1;
    final totalCredits = totals.$2;

    // ----------------------------------------------------------
    // الأصول
    //
    // طبيعتها مدينة
    // الرصيد = مدين - دائن
    // ----------------------------------------------------------

    final cash =
        rawBalance('1000');

    final receivables =
        rawBalance('1100');

    final inventory =
        rawBalance('1200');

    // ----------------------------------------------------------
    // الخصوم
    //
    // طبيعتها دائنة
    // لذلك نعكس الإشارة
    // ----------------------------------------------------------

    final payables =
        -rawBalance('2000');

    // ----------------------------------------------------------
    // الإيرادات
    //
    // طبيعتها دائنة
    // لذلك نعكس الإشارة
    // ----------------------------------------------------------

    final revenue =
        -rawBalance('4000');

    // ----------------------------------------------------------
    // تكلفة البضاعة المباعة + المصروفات التشغيلية
    //
    // كلاهما مصروف وطبيعته مدينة.
    // ----------------------------------------------------------

    final costOfGoodsSold =
        rawBalance('5000');

    final operatingExpenses =
        rawBalance('5100');

    final expenses =
        costOfGoodsSold +
        operatingExpenses;

    // ----------------------------------------------------------
    // النتيجة
    // ----------------------------------------------------------

    return AccountingSummary(
      totalDebits: totalDebits,
      totalCredits: totalCredits,

      cash: cash,
      receivables: receivables,
      payables: payables,
      inventory: inventory,

      revenue: revenue,
      expenses: expenses,
    );
  }
}
