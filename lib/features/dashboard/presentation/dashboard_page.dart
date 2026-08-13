import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/database_providers.dart';
import '../../../services/dashboard_service.dart';

class DashboardPage extends ConsumerStatefulWidget {
  final ValueChanged<int>? onNavigate;

  const DashboardPage({super.key, this.onNavigate});

  @override
  ConsumerState<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends ConsumerState<DashboardPage> {
  late Future<DashboardMetrics> _metrics;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() => _metrics = ref.read(dashboardServiceProvider).load();

  void _refresh() => setState(_load);

  String _money(double value) => value.toStringAsFixed(2);

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xfff6f8fb),
        appBar: AppBar(
          title: const Text('لوحة التحكم'),
          backgroundColor: Colors.transparent,
          elevation: 0,
          actions: [
            IconButton(
              onPressed: _refresh,
              tooltip: 'تحديث البيانات',
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: FutureBuilder<DashboardMetrics>(
          future: _metrics,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting)
              return const Center(child: CircularProgressIndicator());
            if (snapshot.hasError)
              return _errorState(snapshot.error.toString());
            final metrics = snapshot.data!;
            return RefreshIndicator(
              onRefresh: () async {
                _refresh();
                await _metrics;
              },
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 4, 24, 32),
                physics: const AlwaysScrollableScrollPhysics(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _welcome(metrics),
                    const SizedBox(height: 20),
                    _metricsGrid(metrics),
                    const SizedBox(height: 28),
                    _quickAccess(context),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _errorState(String error) {
    return Center(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, color: Colors.red, size: 44),
              const SizedBox(height: 12),
              const Text('تعذر تحميل إحصائيات لوحة التحكم'),
              const SizedBox(height: 8),
              Text(error, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _refresh,
                icon: const Icon(Icons.refresh),
                label: const Text('إعادة المحاولة'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _welcome(DashboardMetrics metrics) {
    return Card(
      color: const Color(0xff12355b),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Row(
          children: [
            const CircleAvatar(
              radius: 28,
              backgroundColor: Color(0xffe6b566),
              child: Icon(Icons.storefront, color: Color(0xff12355b), size: 30),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'ملخص أعمال اليوم',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${metrics.from.toLocal().toString().split(' ').first} — البيانات محدثة من قاعدة النظام',
                    style: const TextStyle(color: Colors.white70),
                  ),
                ],
              ),
            ),
            Text(
              'رصيد الصندوق\n${_money(metrics.cashBalance)}',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _metricsGrid(DashboardMetrics metrics) {
    final cards = [
      DashboardCard(
        title: 'مبيعات اليوم',
        value: _money(metrics.salesToday),
        icon: Icons.point_of_sale,
        color: Colors.blue,
        subtitle: 'الفواتير المكتملة',
      ),
      DashboardCard(
        title: 'مشتريات اليوم',
        value: _money(metrics.purchasesToday),
        icon: Icons.shopping_cart,
        color: Colors.indigo,
        subtitle: 'الفواتير غير الملغاة',
      ),
      DashboardCard(
        title: 'أرباح اليوم',
        value: _money(metrics.profitToday),
        icon: Icons.trending_up,
        color: Colors.green,
        subtitle: 'بعد التكلفة والمصروفات',
      ),
      DashboardCard(
        title: 'مصروفات اليوم',
        value: _money(metrics.expensesToday),
        icon: Icons.money_off,
        color: Colors.red,
        subtitle: 'المصروفات المسجلة',
      ),
      DashboardCard(
        title: 'عدد المنتجات',
        value: '${metrics.productsCount}',
        icon: Icons.inventory_2,
        color: Colors.orange,
        subtitle: 'منتجات نشطة',
      ),
      DashboardCard(
        title: 'العملاء',
        value: '${metrics.customersCount}',
        icon: Icons.people,
        color: Colors.teal,
        subtitle: 'عملاء نشطون',
      ),
      DashboardCard(
        title: 'الموردون',
        value: '${metrics.suppliersCount}',
        icon: Icons.local_shipping,
        color: Colors.purple,
        subtitle: 'موردون نشطون',
      ),
      DashboardCard(
        title: 'رصيد الصندوق',
        value: _money(metrics.cashBalance),
        icon: Icons.account_balance_wallet,
        color: Colors.amber.shade800,
        subtitle: 'من دفتر الحسابات',
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 1200
            ? 4
            : constraints.maxWidth >= 760
            ? 3
            : 2;
        return GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: columns,
          crossAxisSpacing: 14,
          mainAxisSpacing: 14,
          childAspectRatio: 1.7,
          children: cards,
        );
      },
    );
  }

  Widget _quickAccess(BuildContext context) {
    const items = [
      (0, 'الرئيسية', Icons.dashboard),
      (1, 'نقطة البيع', Icons.point_of_sale),
      (2, 'المنتجات والتصنيفات', Icons.inventory_2),
      (3, 'المخزون', Icons.warehouse),
      (4, 'المبيعات', Icons.receipt_long),
      (5, 'المشتريات', Icons.shopping_cart),
      (6, 'العملاء والذمم', Icons.people),
      (7, 'الموردون', Icons.local_shipping),
      (8, 'المصروفات', Icons.money_off),
      (9, 'الحسابات', Icons.account_balance_wallet),
      (10, 'النسخ والاستعادة', Icons.backup),
      (11, 'التقارير', Icons.bar_chart),
      (12, 'التحقق الآلي', Icons.verified),
      (13, 'المرتجعات', Icons.assignment_return),
      (14, 'إعدادات الفاتورة', Icons.settings),
      (15, 'كل الفواتير', Icons.receipt_long),
      (16, 'تنبؤ الأرباح', Icons.insights),
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'الوصول السريع إلى جميع الأقسام',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth >= 1100
                    ? 5
                    : constraints.maxWidth >= 700
                    ? 4
                    : 2;
                return GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: items.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                    childAspectRatio: 2.6,
                  ),
                  itemBuilder: (context, index) {
                    final item = items[index];
                    return InkWell(
                      onTap: widget.onNavigate == null
                          ? null
                          : () => widget.onNavigate!(item.$1),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0xfff6f8fb),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.black12),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Row(
                          children: [
                            Icon(item.$3, color: const Color(0xff12355b)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                item.$2,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class DashboardCard extends StatelessWidget {
  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color color;

  const DashboardCard({
    super.key,
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: color.withAlpha(28),
              child: Icon(icon, color: color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: color,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
