import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../database/app_database.dart';
import '../../../providers/database_providers.dart';
import '../../../services/accounting_service.dart';

class AccountingPage extends ConsumerStatefulWidget {
  const AccountingPage({super.key});

  @override
  ConsumerState<AccountingPage> createState() =>
      _AccountingPageState();
}

class _AccountingPageState extends ConsumerState<AccountingPage> {
  late Future<AccountingSummary> _summaryFuture;
  late Future<List<Account>> _accountsFuture;
  late Future<List<JournalEntry>> _entriesFuture;

  bool _isRebuilding = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  // ============================================================
  // تحميل البيانات
  // ============================================================

  void _reload() {
    final db = ref.read(databaseProvider);
    final accountingService =
        ref.read(accountingServiceProvider);

    _summaryFuture = accountingService.summary();
    _accountsFuture = db.accountsDao.getAll();
    _entriesFuture = db.journalEntriesDao.recent();
  }

  void _refresh() {
    if (!mounted) return;

    setState(() {
      _reload();
    });
  }

  // ============================================================
  // إعادة بناء القيود
  // ============================================================

  Future<void> _rebuild() async {
    if (_isRebuilding) return;

    setState(() {
      _isRebuilding = true;
    });

    try {
      await ref
          .read(accountingServiceProvider)
          .rebuild();

      if (!mounted) return;

      setState(() {
        _reload();
        _isRebuilding = false;
      });

      _showMessage(
        'تمت إعادة بناء وترحيل الحسابات بنجاح',
        isError: false,
      );
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _isRebuilding = false;
      });

      _showMessage(
        'فشل تحديث الحسابات: $error',
        isError: true,
      );
    }
  }

  // ============================================================
  // قيد يدوي
  // ============================================================

  Future<void> _manualEntry() async {
    final descriptionController =
        TextEditingController();

    final amountController =
        TextEditingController();

    String? debitCode;
    String? creditCode;

    try {
      final accounts =
          await ref
              .read(databaseProvider)
              .accountsDao
              .getAll();

      if (!mounted) return;

      if (accounts.isEmpty) {
        _showMessage(
          'لا توجد حسابات في دليل الحسابات',
          isError: true,
        );
        return;
      }

      debitCode = accounts.first.code;

      creditCode = accounts.length > 1
          ? accounts[1].code
          : accounts.first.code;

      await showDialog<void>(
        context: context,
        builder: (dialogContext) {
          return StatefulBuilder(
            builder: (
              context,
              setDialogState,
            ) {
              return AlertDialog(
                title: const Row(
                  children: [
                    Icon(Icons.post_add),
                    SizedBox(width: 10),
                    Text('إضافة قيد يدوي'),
                  ],
                ),
                content: SizedBox(
                  width: 560,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextField(
                          controller:
                              descriptionController,
                          textInputAction:
                              TextInputAction.next,
                          decoration:
                              const InputDecoration(
                            labelText: 'البيان',
                            hintText:
                                'مثال: إيداع نقدي في الصندوق',
                            prefixIcon:
                                Icon(Icons.description_outlined),
                          ),
                        ),

                        const SizedBox(height: 16),

                        TextField(
                          controller:
                              amountController,
                          keyboardType:
                              const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration:
                              const InputDecoration(
                            labelText: 'المبلغ',
                            prefixIcon:
                                Icon(Icons.payments_outlined),
                          ),
                        ),

                        const SizedBox(height: 16),

                        DropdownButtonFormField<String>(
                          value: debitCode,
                          isExpanded: true,
                          decoration:
                              const InputDecoration(
                            labelText:
                                'الحساب المدين',
                            prefixIcon:
                                Icon(Icons.arrow_downward),
                          ),
                          items: accounts
                              .map(
                                (account) =>
                                    DropdownMenuItem<String>(
                                  value: account.code,
                                  child: Text(
                                    '${account.code} - ${account.name}',
                                    overflow:
                                        TextOverflow.ellipsis,
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (value) {
                            setDialogState(() {
                              debitCode = value;
                            });
                          },
                        ),

                        const SizedBox(height: 16),

                        DropdownButtonFormField<String>(
                          value: creditCode,
                          isExpanded: true,
                          decoration:
                              const InputDecoration(
                            labelText:
                                'الحساب الدائن',
                            prefixIcon:
                                Icon(Icons.arrow_upward),
                          ),
                          items: accounts
                              .map(
                                (account) =>
                                    DropdownMenuItem<String>(
                                  value: account.code,
                                  child: Text(
                                    '${account.code} - ${account.name}',
                                    overflow:
                                        TextOverflow.ellipsis,
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (value) {
                            setDialogState(() {
                              creditCode = value;
                            });
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () =>
                        Navigator.pop(dialogContext),
                    child: const Text('إلغاء'),
                  ),
                  FilledButton.icon(
                    icon: const Icon(Icons.check),
                    label: const Text('ترحيل القيد'),
                    onPressed: () async {
                      final description =
                          descriptionController.text
                              .trim();

                      final amount =
                          double.tryParse(
                            amountController.text
                                .trim(),
                          ) ??
                          0;

                      if (description.isEmpty) {
                        _showDialogMessage(
                          dialogContext,
                          'يرجى إدخال بيان القيد',
                        );
                        return;
                      }

                      if (amount <= 0) {
                        _showDialogMessage(
                          dialogContext,
                          'يجب أن يكون المبلغ أكبر من صفر',
                        );
                        return;
                      }

                      if (debitCode == null ||
                          creditCode == null) {
                        _showDialogMessage(
                          dialogContext,
                          'يرجى اختيار الحسابات',
                        );
                        return;
                      }

                      if (debitCode ==
                          creditCode) {
                        _showDialogMessage(
                          dialogContext,
                          'لا يمكن اختيار نفس الحساب مدينًا ودائنًا',
                        );
                        return;
                      }

                      try {
                        await ref
                            .read(
                              accountingServiceProvider,
                            )
                            .postManual(
                              description:
                                  description,
                              debitCode:
                                  debitCode!,
                              creditCode:
                                  creditCode!,
                              amount: amount,
                            );

                        if (!dialogContext.mounted) {
                          return;
                        }

                        Navigator.pop(
                          dialogContext,
                        );

                        _refresh();

                        if (!mounted) return;

                        _showMessage(
                          'تم ترحيل القيد بنجاح',
                          isError: false,
                        );
                      } catch (error) {
                        if (!dialogContext.mounted) {
                          return;
                        }

                        _showDialogMessage(
                          dialogContext,
                          error.toString(),
                        );
                      }
                    },
                  ),
                ],
              );
            },
          );
        },
      );
    } finally {
      descriptionController.dispose();
      amountController.dispose();
    }
  }

  // ============================================================
  // الرسائل
  // ============================================================

  void _showMessage(
    String message, {
    required bool isError,
  }) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(message),
          backgroundColor:
              isError ? Colors.red.shade700 : null,
        ),
      );
  }

  void _showDialogMessage(
    BuildContext context,
    String message,
  ) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  // ============================================================
  // تنسيق الأرقام
  // ============================================================

  String _money(double value) {
    if (value.abs() < 0.005) {
      return '0';
    }

    if (value == value.roundToDouble()) {
      return value.toInt().toString();
    }

    return value.toStringAsFixed(2);
  }

  // ============================================================
  // البطاقة الرئيسية للإحصائيات
  // ============================================================

  Widget _metricCard({
    required String title,
    required double value,
    required IconData icon,
    required Color color,
    String? subtitle,
  }) {
    return Card(
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: color.withAlpha(25),
                borderRadius:
                    BorderRadius.circular(16),
              ),
              child: Icon(
                icon,
                color: color,
                size: 27,
              ),
            ),

            const SizedBox(width: 14),

            Expanded(
              child: Column(
                crossAxisAlignment:
                    CrossAxisAlignment.start,
                mainAxisAlignment:
                    MainAxisAlignment.center,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow:
                        TextOverflow.ellipsis,
                    style: TextStyle(
                      color:
                          Colors.grey.shade700,
                      fontWeight:
                          FontWeight.w600,
                    ),
                  ),

                  const SizedBox(height: 7),

                  FittedBox(
                    alignment:
                        Alignment.centerRight,
                    fit: BoxFit.scaleDown,
                    child: Text(
                      _money(value),
                      style: TextStyle(
                        fontSize: 25,
                        fontWeight:
                            FontWeight.w800,
                        color: color,
                      ),
                    ),
                  ),

                  if (subtitle != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow:
                          TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color:
                            Colors.grey.shade500,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // شبكة الإحصائيات
  // ============================================================

  Widget _metricsGrid(
    AccountingSummary summary,
  ) {
    final cards = [
      _metricCard(
        title: 'الصندوق',
        value: summary.cash,
        icon: Icons.account_balance_wallet,
        color: Colors.green,
        subtitle: 'الرصيد الحالي',
      ),

      _metricCard(
        title: 'ذمم العملاء',
        value: summary.receivables,
        icon: Icons.people_alt_outlined,
        color: Colors.blue,
        subtitle: 'المبالغ المستحقة',
      ),

      _metricCard(
        title: 'ذمم الموردين',
        value: summary.payables,
        icon: Icons.local_shipping_outlined,
        color: Colors.orange,
        subtitle: 'المبالغ المستحقة',
      ),

      _metricCard(
        title: 'المخزون',
        value: summary.inventory,
        icon: Icons.inventory_2_outlined,
        color: Colors.indigo,
        subtitle: 'قيمة المخزون المحاسبية',
      ),

      _metricCard(
        title: 'الإيرادات',
        value: summary.revenue,
        icon: Icons.trending_up,
        color: Colors.teal,
        subtitle: 'إيرادات المبيعات',
      ),

      _metricCard(
        title: 'إجمالي المصروفات',
        value: summary.expenses,
        icon: Icons.money_off_csred_outlined,
        color: Colors.red,
        subtitle: 'التكلفة + التشغيل',
      ),

      _metricCard(
        title: 'صافي الربح',
        value: summary.profit,
        icon: summary.profit >= 0
            ? Icons.arrow_upward
            : Icons.arrow_downward,
        color: summary.profit >= 0
            ? Colors.green
            : Colors.red,
        subtitle:
            'الإيرادات - إجمالي المصروفات',
      ),

      _metricCard(
        title: 'رأس المال',
        value: _calculateEquity(summary),
        icon: Icons.account_balance_outlined,
        color: Colors.purple,
        subtitle: 'المركز المالي',
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final width =
            constraints.maxWidth;

        final columns = width >= 1250
            ? 4
            : width >= 850
                ? 3
                : width >= 550
                    ? 2
                    : 1;

        return GridView.builder(
          itemCount: cards.length,
          shrinkWrap: true,
          physics:
              const NeverScrollableScrollPhysics(),
          gridDelegate:
              SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: 14,
            mainAxisSpacing: 14,
            mainAxisExtent: 125,
          ),
          itemBuilder: (_, index) =>
              cards[index],
        );
      },
    );
  }

  // ============================================================
  // حساب حقوق الملكية التقريبية
  // ============================================================

  double _calculateEquity(
    AccountingSummary summary,
  ) {
    return summary.cash +
        summary.receivables +
        summary.inventory -
        summary.payables;
  }

  // ============================================================
  // حالة الميزان
  // ============================================================

  Widget _balanceStatus(
    AccountingSummary summary,
  ) {
    final balanced =
        summary.balanced;

    return Card(
      elevation: 0,
      color: balanced
          ? Colors.green.shade50
          : Colors.red.shade50,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: balanced
                    ? Colors.green.withAlpha(25)
                    : Colors.red.withAlpha(25),
                shape: BoxShape.circle,
              ),
              child: Icon(
                balanced
                    ? Icons.check_circle
                    : Icons.error,
                color: balanced
                    ? Colors.green
                    : Colors.red,
                size: 28,
              ),
            ),

            const SizedBox(width: 14),

            Expanded(
              child: Column(
                crossAxisAlignment:
                    CrossAxisAlignment.start,
                children: [
                  Text(
                    balanced
                        ? 'ميزان المراجعة متوازن'
                        : 'يوجد فرق في ميزان المراجعة',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight:
                          FontWeight.bold,
                      color: balanced
                          ? Colors.green.shade800
                          : Colors.red.shade800,
                    ),
                  ),

                  const SizedBox(height: 5),

                  Text(
                    'إجمالي المدين: ${_money(summary.totalDebits)}  •  '
                    'إجمالي الدائن: ${_money(summary.totalCredits)}',
                    style: TextStyle(
                      color: Colors.grey.shade700,
                    ),
                  ),
                ],
              ),
            ),

            if (!balanced)
              Text(
                'الفرق: ${_money(summary.difference.abs())}',
                style: TextStyle(
                  color: Colors.red.shade700,
                  fontWeight:
                      FontWeight.bold,
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // دليل الحسابات
  // ============================================================

  Widget _accountsSection() {
    return FutureBuilder<List<Account>>(
      future: _accountsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState ==
            ConnectionState.waiting) {
          return const _SectionLoading();
        }

        if (snapshot.hasError) {
          return _sectionError(
            'تعذر تحميل دليل الحسابات',
          );
        }

        final accounts =
            snapshot.data ?? [];

        if (accounts.isEmpty) {
          return const _EmptySection(
            icon: Icons.account_tree_outlined,
            title: 'لا توجد حسابات',
          );
        }

        final db =
            ref.read(databaseProvider);

        return Card(
          elevation: 0,
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (int i = 0;
                  i < accounts.length;
                  i++) ...[
                _accountTile(
                  accounts[i],
                  db,
                ),
                if (i !=
                    accounts.length - 1)
                  const Divider(
                    height: 1,
                  ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _accountTile(
    Account account,
    AppDatabase db,
  ) {
    return FutureBuilder<double>(
      future: db.journalLinesDao
          .balance(account.id),
      builder: (context, snapshot) {
        final balance =
            snapshot.data ?? 0;

        return ListTile(
          contentPadding:
              const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 4,
          ),
          leading: Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: Colors.blue
                  .withAlpha(18),
              borderRadius:
                  BorderRadius.circular(13),
            ),
            alignment: Alignment.center,
            child: Text(
              account.code,
              style: const TextStyle(
                fontWeight:
                    FontWeight.bold,
                fontSize: 11,
              ),
            ),
          ),

          title: Text(
            account.name,
            style: const TextStyle(
              fontWeight:
                  FontWeight.w600,
            ),
          ),

          subtitle: Text(
            _accountTypeName(
              account.type,
            ),
          ),

          trailing: Text(
            _money(balance),
            style: TextStyle(
              fontSize: 16,
              fontWeight:
                  FontWeight.bold,
              color: balance >= 0
                  ? Colors.green.shade700
                  : Colors.red.shade700,
            ),
          ),
        );
      },
    );
  }

  String _accountTypeName(
    String type,
  ) {
    switch (type) {
      case 'asset':
        return 'أصل';
      case 'liability':
        return 'التزام';
      case 'equity':
        return 'حقوق ملكية';
      case 'revenue':
        return 'إيراد';
      case 'expense':
        return 'مصروف';
      default:
        return type;
    }
  }

  // ============================================================
  // آخر القيود
  // ============================================================

  Widget _entriesSection() {
    return FutureBuilder<List<JournalEntry>>(
      future: _entriesFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState ==
            ConnectionState.waiting) {
          return const _SectionLoading();
        }

        if (snapshot.hasError) {
          return _sectionError(
            'تعذر تحميل القيود',
          );
        }

        final entries =
            snapshot.data ?? [];

        if (entries.isEmpty) {
          return const _EmptySection(
            icon: Icons.receipt_long_outlined,
            title: 'لا توجد قيود محاسبية',
          );
        }

        final visible =
            entries.take(20).toList();

        return Card(
          elevation: 0,
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (int i = 0;
                  i < visible.length;
                  i++) ...[
                _entryTile(
                  visible[i],
                ),
                if (i !=
                    visible.length - 1)
                  const Divider(
                    height: 1,
                  ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _entryTile(
    JournalEntry entry,
  ) {
    return ListTile(
      contentPadding:
          const EdgeInsets.symmetric(
        horizontal: 18,
        vertical: 5,
      ),

      leading: Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          color: Colors.indigo
              .withAlpha(18),
          borderRadius:
              BorderRadius.circular(13),
        ),
        child: const Icon(
          Icons.receipt_long_outlined,
          color: Colors.indigo,
        ),
      ),

      title: Text(
        entry.description,
        maxLines: 1,
        overflow:
            TextOverflow.ellipsis,
        style: const TextStyle(
          fontWeight:
              FontWeight.w600,
        ),
      ),

      subtitle: Text(
        '${entry.entryNumber} • '
        '${_formatDate(entry.entryDate)}',
      ),

      trailing: Container(
        padding:
            const EdgeInsets.symmetric(
          horizontal: 10,
          vertical: 6,
        ),
        decoration: BoxDecoration(
          color: Colors.green
              .withAlpha(18),
          borderRadius:
              BorderRadius.circular(20),
        ),
        child: Text(
          entry.status,
          style: const TextStyle(
            fontWeight:
                FontWeight.w600,
            fontSize: 12,
          ),
        ),
      ),
    );
  }

  // ============================================================
  // تاريخ
  // ============================================================

  String _formatDate(
    DateTime date,
  ) {
    final local =
        date.toLocal();

    return '${local.day.toString().padLeft(2, '0')}/'
        '${local.month.toString().padLeft(2, '0')}/'
        '${local.year}';
  }

  // ============================================================
  // خطأ القسم
  // ============================================================

  Widget _sectionError(
    String message,
  ) {
    return Card(
      elevation: 0,
      child: Padding(
        padding:
            const EdgeInsets.all(24),
        child: Center(
          child: Text(
            message,
            style: TextStyle(
              color:
                  Colors.red.shade700,
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // الصفحة الرئيسية
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection:
          TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text(
            'الحسابات',
            style: TextStyle(
              fontWeight:
                  FontWeight.bold,
            ),
          ),

          actions: [
            Tooltip(
              message:
                  'إضافة قيد يدوي',
              child: IconButton(
                onPressed:
                    _manualEntry,
                icon: const Icon(
                  Icons.add_card_outlined,
                ),
              ),
            ),

            Tooltip(
              message:
                  'إعادة بناء الحسابات',
              child: IconButton(
                onPressed:
                    _isRebuilding
                        ? null
                        : _rebuild,
                icon:
                    _isRebuilding
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child:
                                CircularProgressIndicator(
                              strokeWidth:
                                  2,
                            ),
                          )
                        : const Icon(
                            Icons.sync,
                          ),
              ),
            ),

            Tooltip(
              message:
                  'تحديث',
              child: IconButton(
                onPressed:
                    _isRebuilding
                        ? null
                        : _refresh,
                icon: const Icon(
                  Icons.refresh,
                ),
              ),
            ),

            const SizedBox(width: 8),
          ],
        ),

        body: FutureBuilder<AccountingSummary>(
          future: _summaryFuture,
          builder: (
            context,
            snapshot,
          ) {
            if (snapshot.connectionState ==
                ConnectionState.waiting) {
              return const Center(
                child:
                    CircularProgressIndicator(),
              );
            }

            if (snapshot.hasError) {
              return _buildErrorState(
                snapshot.error,
              );
            }

            final summary =
                snapshot.data;

            if (summary == null) {
              return _buildErrorState(
                'لم يتم العثور على بيانات الحسابات',
              );
            }

            return RefreshIndicator(
              onRefresh: () async {
                _refresh();
                await _summaryFuture;
              },
              child: SingleChildScrollView(
                physics:
                    const AlwaysScrollableScrollPhysics(),
                padding:
                    const EdgeInsets.fromLTRB(
                  24,
                  20,
                  24,
                  40,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints:
                        const BoxConstraints(
                      maxWidth: 1450,
                    ),
                    child: Column(
                      crossAxisAlignment:
                          CrossAxisAlignment.stretch,
                      children: [
                        _pageHeader(
                          summary,
                        ),

                        const SizedBox(
                          height: 18,
                        ),

                        _balanceStatus(
                          summary,
                        ),

                        const SizedBox(
                          height: 20,
                        ),

                        _metricsGrid(
                          summary,
                        ),

                        const SizedBox(
                          height: 30,
                        ),

                        _sectionHeader(
                          title:
                              'دليل الحسابات',
                          icon:
                              Icons.account_tree_outlined,
                        ),

                        const SizedBox(
                          height: 10,
                        ),

                        _accountsSection(),

                        const SizedBox(
                          height: 30,
                        ),

                        _sectionHeader(
                          title:
                              'آخر القيود المحاسبية',
                          icon:
                              Icons.receipt_long_outlined,
                        ),

                        const SizedBox(
                          height: 10,
                        ),

                        _entriesSection(),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  // ============================================================
  // رأس الصفحة
  // ============================================================

  Widget _pageHeader(
    AccountingSummary summary,
  ) {
    final profit = summary.profit;

    return Card(
      elevation: 0,
      color: const Color(0xff12355b),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding:
            const EdgeInsets.all(24),
        child: LayoutBuilder(
          builder:
              (context, constraints) {
            final compact =
                constraints.maxWidth <
                    700;

            final title =
                Column(
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              children: [
                const Text(
                  'المركز المالي والحسابات',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight:
                        FontWeight.w800,
                  ),
                ),

                const SizedBox(
                  height: 8,
                ),

                Text(
                  'ملخص حقيقي مبني على القيود المحاسبية المسجلة في النظام',
                  style: TextStyle(
                    color: Colors.white
                        .withAlpha(190),
                    fontSize: 14,
                  ),
                ),
              ],
            );

            final profitWidget =
                Container(
              padding:
                  const EdgeInsets.symmetric(
                horizontal: 18,
                vertical: 14,
              ),
              decoration:
                  BoxDecoration(
                color: Colors.white
                    .withAlpha(18),
                borderRadius:
                    BorderRadius.circular(
                  16,
                ),
                border: Border.all(
                  color: Colors.white
                      .withAlpha(30),
                ),
              ),
              child: Column(
                crossAxisAlignment:
                    CrossAxisAlignment.start,
                children: [
                  Text(
                    'صافي الربح',
                    style: TextStyle(
                      color: Colors.white
                          .withAlpha(180),
                    ),
                  ),
                  const SizedBox(
                    height: 4,
                  ),
                  Text(
                    _money(profit),
                    style: TextStyle(
                      color: profit >= 0
                          ? Colors.greenAccent
                          : Colors.redAccent,
                      fontSize: 24,
                      fontWeight:
                          FontWeight.w800,
                    ),
                  ),
                ],
              ),
            );

            if (compact) {
              return Column(
                crossAxisAlignment:
                    CrossAxisAlignment
                        .stretch,
                children: [
                  title,
                  const SizedBox(
                    height: 18,
                  ),
                  profitWidget,
                ],
              );
            }

            return Row(
              children: [
                Expanded(
                  child: title,
                ),
                const SizedBox(
                  width: 20,
                ),
                profitWidget,
              ],
            );
          },
        ),
      ),
    );
  }

  // ============================================================
  // عنوان القسم
  // ============================================================

  Widget _sectionHeader({
    required String title,
    required IconData icon,
  }) {
    return Row(
      children: [
        Icon(
          icon,
          size: 23,
          color:
              const Color(0xff12355b),
        ),

        const SizedBox(width: 9),

        Text(
          title,
          style: const TextStyle(
            fontSize: 20,
            fontWeight:
                FontWeight.w800,
          ),
        ),
      ],
    );
  }

  // ============================================================
  // حالة الخطأ الرئيسية
  // ============================================================

  Widget _buildErrorState(
    Object? error,
  ) {
    return Center(
      child: Card(
        margin:
            const EdgeInsets.all(24),
        child: Padding(
          padding:
              const EdgeInsets.all(30),
          child: Column(
            mainAxisSize:
                MainAxisSize.min,
            children: [
              Container(
                width: 70,
                height: 70,
                decoration:
                    BoxDecoration(
                  color: Colors.red
                      .withAlpha(20),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons
                      .account_balance_outlined,
                  color: Colors.red,
                  size: 35,
                ),
              ),

              const SizedBox(
                height: 16,
              ),

              const Text(
                'تعذر تحميل الحسابات',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight:
                      FontWeight.bold,
                ),
              ),

              const SizedBox(
                height: 8,
              ),

              Text(
                '$error',
                textAlign:
                    TextAlign.center,
                style: TextStyle(
                  color:
                      Colors.grey.shade600,
                ),
              ),

              const SizedBox(
                height: 20,
              ),

              FilledButton.icon(
                onPressed: _refresh,
                icon: const Icon(
                  Icons.refresh,
                ),
                label:
                    const Text(
                  'إعادة المحاولة',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ================================================================
// عناصر مساعدة للتحميل
// ================================================================

class _SectionLoading extends StatelessWidget {
  const _SectionLoading();

  @override
  Widget build(BuildContext context) {
    return const Card(
      elevation: 0,
      child: Padding(
        padding:
            EdgeInsets.all(35),
        child: Center(
          child:
              CircularProgressIndicator(),
        ),
      ),
    );
  }
}

// ================================================================
// قسم فارغ
// ================================================================

class _EmptySection extends StatelessWidget {
  final IconData icon;
  final String title;

  const _EmptySection({
    required this.icon,
    required this.title,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      child: Padding(
        padding:
            const EdgeInsets.all(35),
        child: Column(
          children: [
            Icon(
              icon,
              size: 45,
              color:
                  Colors.grey.shade400,
            ),
            const SizedBox(
              height: 10,
            ),
            Text(
              title,
              style: TextStyle(
                color:
                    Colors.grey.shade600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
