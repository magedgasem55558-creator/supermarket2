import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../database/app_database.dart';
import '../../../providers/database_providers.dart';
import '../../../services/accounting_service.dart';

class AccountingPage extends ConsumerStatefulWidget {
  const AccountingPage({super.key});

  @override
  ConsumerState<AccountingPage> createState() => _AccountingPageState();
}

class _AccountingPageState extends ConsumerState<AccountingPage> {
  late Future<AccountingSummary> _summary;
  late Future<List<Account>> _accounts;
  late Future<List<JournalEntry>> _entries;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    final db = ref.read(databaseProvider);
    _summary = ref.read(accountingServiceProvider).summary();
    _accounts = db.accountsDao.getAll();
    _entries = db.journalEntriesDao.recent();
  }

  void _refresh() => setState(_reload);

  Future<void> _rebuild() async {
    try {
      await ref.read(accountingServiceProvider).rebuild();
      if (!mounted) return;
      setState(_reload);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تمت إعادة ترحيل الحسابات ومطابقة القيود'),
        ),
      );
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('فشل الترحيل: $error')));
    }
  }

  Future<void> _manualEntry() async {
    final description = TextEditingController();
    final amount = TextEditingController();
    String debit = '1000';
    String credit = '5100';
    final accounts = await ref.read(databaseProvider).accountsDao.getAll();
    try {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: const Text('قيد يدوي / حركة صندوق'),
            content: SizedBox(
              width: 520,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: description,
                    decoration: const InputDecoration(labelText: 'البيان'),
                  ),
                  TextField(
                    controller: amount,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'المبلغ'),
                  ),
                  DropdownButtonFormField<String>(
                    value: debit,
                    decoration: const InputDecoration(
                      labelText: 'الحساب المدين',
                    ),
                    items: accounts
                        .map(
                          (account) => DropdownMenuItem(
                            value: account.code,
                            child: Text('${account.code} - ${account.name}'),
                          ),
                        )
                        .toList(),
                    onChanged: (value) =>
                        setDialogState(() => debit = value ?? debit),
                  ),
                  DropdownButtonFormField<String>(
                    value: credit,
                    decoration: const InputDecoration(
                      labelText: 'الحساب الدائن',
                    ),
                    items: accounts
                        .map(
                          (account) => DropdownMenuItem(
                            value: account.code,
                            child: Text('${account.code} - ${account.name}'),
                          ),
                        )
                        .toList(),
                    onChanged: (value) =>
                        setDialogState(() => credit = value ?? credit),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: () async {
                  try {
                    await ref
                        .read(accountingServiceProvider)
                        .postManual(
                          description: description.text,
                          debitCode: debit,
                          creditCode: credit,
                          amount: double.tryParse(amount.text) ?? 0,
                        );
                    if (dialogContext.mounted) Navigator.pop(dialogContext);
                    if (mounted) setState(_reload);
                  } catch (error) {
                    if (dialogContext.mounted)
                      ScaffoldMessenger.of(
                        dialogContext,
                      ).showSnackBar(SnackBar(content: Text(error.toString())));
                  }
                },
                child: const Text('ترحيل القيد'),
              ),
            ],
          ),
        ),
      );
    } finally {
      description.dispose();
      amount.dispose();
    }
  }

  Widget _metric(String title, double value, IconData icon, Color color) =>
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: color.withAlpha(30),
                child: Icon(icon, color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title),
                    const SizedBox(height: 6),
                    Text(
                      value.toStringAsFixed(2),
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('الحسابات'),
          actions: [
            IconButton(
              onPressed: _manualEntry,
              icon: const Icon(Icons.add_card),
            ),
            IconButton(onPressed: _rebuild, icon: const Icon(Icons.sync)),
            IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh)),
          ],
        ),
        body: FutureBuilder<AccountingSummary>(
          future: _summary,
          builder: (context, summarySnapshot) {
            if (summarySnapshot.connectionState == ConnectionState.waiting)
              return const Center(child: CircularProgressIndicator());
            if (summarySnapshot.hasError)
              return Center(
                child: Text('تعذر تحميل الحسابات: ${summarySnapshot.error}'),
              );
            final summary = summarySnapshot.data!;
            return SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Card(
                    color: summary.balanced
                        ? Colors.green.shade50
                        : Colors.red.shade50,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Icon(
                            summary.balanced ? Icons.check_circle : Icons.error,
                            color: summary.balanced ? Colors.green : Colors.red,
                          ),
                          const SizedBox(width: 10),
                          Text(
                            summary.balanced
                                ? 'ميزان المراجعة متوازن'
                                : 'يوجد فرق في ميزان المراجعة',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  GridView.count(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisCount: MediaQuery.sizeOf(context).width > 1000
                        ? 4
                        : 2,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                    children: [
                      _metric(
                        'الصندوق',
                        summary.cash,
                        Icons.account_balance_wallet,
                        Colors.green,
                      ),
                      _metric(
                        'ذمم العملاء',
                        summary.receivables,
                        Icons.people,
                        Colors.blue,
                      ),
                      _metric(
                        'ذمم الموردين',
                        summary.payables,
                        Icons.local_shipping,
                        Colors.orange,
                      ),
                      _metric(
                        'المخزون',
                        summary.inventory,
                        Icons.inventory_2,
                        Colors.indigo,
                      ),
                      _metric(
                        'الإيرادات',
                        summary.revenue,
                        Icons.trending_up,
                        Colors.teal,
                      ),
                      _metric(
                        'المصروفات',
                        summary.expenses,
                        Icons.money_off,
                        Colors.red,
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Text(
                        'دليل الحسابات',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const Spacer(),
                      Text(
                        'مدين: ${summary.totalDebits.toStringAsFixed(2)} | دائن: ${summary.totalCredits.toStringAsFixed(2)}',
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  FutureBuilder<List<Account>>(
                    future: _accounts,
                    builder: (context, snapshot) {
                      final accounts = snapshot.data ?? [];
                      return Card(
                        child: Column(
                          children: accounts.map((account) {
                            return ListTile(
                              leading: Text(
                                account.code,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              title: Text(account.name),
                              subtitle: Text(account.type),
                              trailing: FutureBuilder<double>(
                                future: ref
                                    .read(databaseProvider)
                                    .journalLinesDao
                                    .balance(account.id),
                                builder: (context, balanceSnapshot) => Text(
                                  (balanceSnapshot.data ?? 0).toStringAsFixed(
                                    2,
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'آخر القيود',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  FutureBuilder<List<JournalEntry>>(
                    future: _entries,
                    builder: (context, snapshot) {
                      final entries = snapshot.data ?? [];
                      return Card(
                        child: Column(
                          children: entries.take(20).map((entry) {
                            return ListTile(
                              leading: const Icon(Icons.receipt_long),
                              title: Text(entry.description),
                              subtitle: Text(
                                '${entry.entryNumber} | ${entry.entryDate.toLocal()}',
                              ),
                              trailing: Text(entry.status),
                            );
                          }).toList(),
                        ),
                      );
                    },
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
