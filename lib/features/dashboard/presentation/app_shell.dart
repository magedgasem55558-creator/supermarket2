import 'package:flutter/material.dart';
import '../../catalog/presentation/catalog_page.dart';
import '../../sales/pages/sales_page.dart';
import '../../inventory/pages/inventory_management_page.dart';
import '../../backup/presentation/backup_restore_page.dart';
import '../../validation/presentation/automated_validation_page.dart';
import '../../returns/presentation/returns_page.dart';
import '../../accounting/presentation/accounting_page.dart';
import '../../settings/invoice_settings_page.dart';
import '../../invoices/presentation/invoices_page.dart';
import '../../forecast/presentation/profit_forecast_page.dart';
import '../../suppliers/presentation/suppliers_page.dart';
import '../../purchases/presentation/purchases_page.dart';
import '../../expenses/presentation/expenses_page.dart';
import '../../customers/presentation/customers_page.dart';
import '../../reports/presentation/reports_page.dart';
import 'dashboard_page.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _selectedIndex = 0;

  List<Widget> get _pages => [
    DashboardPage(
      onNavigate: (index) => setState(() => _selectedIndex = index),
    ),
    const SalesPage(),
    const CatalogPage(),
    const InventoryManagementPage(),
    const InvoicesPage(initialType: 'sale', title: 'المبيعات والفواتير'),
    const PurchasesPage(),
    const CustomersPage(),
    const SuppliersPage(),
    const ExpensesPage(),
    const AccountingPage(),
    const BackupRestorePage(),
    const ReportsPage(),
    const AutomatedValidationPage(),
    const ReturnsPage(),
    const InvoiceSettingsPage(),
    const InvoicesPage(),
    const ProfitForecastPage(),
  ];

  final List<NavigationRailDestination> _destinations = const [
    NavigationRailDestination(
      icon: Icon(Icons.dashboard_outlined),
      selectedIcon: Icon(Icons.dashboard),
      label: Text('الرئيسية'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.point_of_sale_outlined),
      selectedIcon: Icon(Icons.point_of_sale),
      label: Text('نقطة البيع'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.inventory_2_outlined),
      selectedIcon: Icon(Icons.inventory_2),
      label: Text('المنتجات'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.warehouse_outlined),
      selectedIcon: Icon(Icons.warehouse),
      label: Text('المخزون'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.receipt_long_outlined),
      selectedIcon: Icon(Icons.receipt_long),
      label: Text('المبيعات'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.shopping_cart_outlined),
      selectedIcon: Icon(Icons.shopping_cart),
      label: Text('المشتريات'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.people_outline),
      selectedIcon: Icon(Icons.people),
      label: Text('العملاء'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.local_shipping_outlined),
      selectedIcon: Icon(Icons.local_shipping),
      label: Text('الموردون'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.money_off_outlined),
      selectedIcon: Icon(Icons.money_off),
      label: Text('المصروفات'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.account_balance_wallet_outlined),
      selectedIcon: Icon(Icons.account_balance_wallet),
      label: Text('الحسابات'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.backup_outlined),
      selectedIcon: Icon(Icons.backup),
      label: Text('النسخ والاستعادة'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.bar_chart_outlined),
      selectedIcon: Icon(Icons.bar_chart),
      label: Text('التقارير'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.manage_accounts_outlined),
      selectedIcon: Icon(Icons.manage_accounts),
      label: Text('التحقق الآلي'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.settings_outlined),
      selectedIcon: Icon(Icons.settings),
      label: Text('المرتجعات'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.settings_outlined),
      selectedIcon: Icon(Icons.settings),
      label: Text('الإعدادات'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.receipt_long_outlined),
      selectedIcon: Icon(Icons.receipt_long),
      label: Text('كل الفواتير'),
    ),
    NavigationRailDestination(
      icon: Icon(Icons.insights_outlined),
      selectedIcon: Icon(Icons.insights),
      label: Text('تنبؤ الأرباح'),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: _selectedIndex,
              onDestinationSelected: (index) {
                setState(() {
                  _selectedIndex = index;
                });
              },
              labelType: NavigationRailLabelType.all,
              destinations: _destinations,
            ),
            const VerticalDivider(width: 1),
            Expanded(child: _pages[_selectedIndex]),
          ],
        ),
      ),
    );
  }
}

class PlaceholderPage extends StatelessWidget {
  final String title;

  const PlaceholderPage({super.key, required this.title});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        title,
        style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
      ),
    );
  }
}
