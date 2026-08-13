import 'package:drift/drift.dart';

import '../database/app_database.dart';

class ReturnLineInput {
  final int productId;
  final String productName;
  final String barcode;
  final double unitPrice;
  final double quantity;

  const ReturnLineInput({
    required this.productId,
    required this.productName,
    required this.barcode,
    required this.unitPrice,
    required this.quantity,
  });
}

class ReturnsService {
  final AppDatabase db;

  ReturnsService(this.db);

  Future<List<ReturnLineInput>> saleLines(int saleId) async {
    final items = await db.saleItemsDao.getBySaleId(saleId);
    return items
        .map(
          (item) => ReturnLineInput(
            productId: item.productId,
            productName: item.productName,
            barcode: item.barcode,
            unitPrice: item.unitPrice,
            quantity: item.quantity,
          ),
        )
        .toList();
  }

  Future<List<ReturnLineInput>> purchaseLines(int purchaseId) async {
    final items = await db.purchaseItemsDao.byPurchase(purchaseId);
    return items
        .map(
          (item) => ReturnLineInput(
            productId: item.productId,
            productName: item.productName,
            barcode: item.barcode,
            unitPrice: item.unitPrice,
            quantity: item.quantity,
          ),
        )
        .toList();
  }

  Future<double> _returnedQuantity({
    required String type,
    required int sourceId,
    required int productId,
  }) async {
    final sourceColumn = type == 'sale_return' ? 'sale_id' : 'purchase_id';
    final rows = await db
        .customSelect(
          'SELECT COALESCE(SUM(ri.quantity), 0) AS value FROM return_items ri JOIN returns r ON r.id = ri.return_id WHERE r.type = ? AND r.$sourceColumn = ? AND r.status = ? AND ri.product_id = ?',
          variables: [
            Variable.withString(type),
            Variable.withInt(sourceId),
            Variable.withString('completed'),
            Variable.withInt(productId),
          ],
          readsFrom: {db.returns, db.returnItems},
        )
        .getSingle();
    return rows.read<double>('value');
  }

  Future<int> createSaleReturn({
    required int saleId,
    required List<ReturnLineInput> items,
    String? reason,
    String? notes,
  }) async {
    final sale = await db.salesDao.getById(saleId);
    if (sale == null || sale.status != 'completed')
      throw Exception('فاتورة البيع غير موجودة أو غير مكتملة');
    final customerId = sale.customerId;
    return _create(
      type: 'sale_return',
      saleId: saleId,
      customerId: customerId,
      items: items,
      reason: reason,
      notes: notes,
    );
  }

  Future<int> createPurchaseReturn({
    required int purchaseId,
    required List<ReturnLineInput> items,
    String? reason,
    String? notes,
  }) async {
    final purchase = await db.purchasesDao.getById(purchaseId);
    if (purchase == null || purchase.status != 'completed')
      throw Exception('فاتورة الشراء غير موجودة أو غير مكتملة');
    return _create(
      type: 'purchase_return',
      purchaseId: purchaseId,
      supplierId: purchase.supplierId,
      items: items,
      reason: reason,
      notes: notes,
    );
  }

  Future<int> _create({
    required String type,
    int? saleId,
    int? purchaseId,
    int? customerId,
    int? supplierId,
    required List<ReturnLineInput> items,
    String? reason,
    String? notes,
  }) async {
    if (items.isEmpty) throw Exception('يجب إضافة صنف واحد على الأقل');
    final sourceId = saleId ?? purchaseId!;
    return db.transaction(() async {
      final returnNumber = 'RET-${DateTime.now().millisecondsSinceEpoch}';
      var total = 0.0;
      for (final item in items) {
        if (item.quantity <= 0)
          throw Exception('كمية المرتجع يجب أن تكون أكبر من صفر');
        final alreadyReturned = await _returnedQuantity(
          type: type,
          sourceId: sourceId,
          productId: item.productId,
        );
        final double sourceQuantity;
        if (type == 'sale_return') {
          final sourceLines = await db.saleItemsDao.getBySaleId(sourceId);
          sourceQuantity = sourceLines
              .where((line) => line.productId == item.productId)
              .fold<double>(0, (sum, line) => sum + line.quantity);
        } else {
          final sourceLines = await db.purchaseItemsDao.byPurchase(sourceId);
          sourceQuantity = sourceLines
              .where((line) => line.productId == item.productId)
              .fold<double>(0, (sum, line) => sum + line.quantity);
        }
        if (sourceQuantity == 0 ||
            alreadyReturned + item.quantity > sourceQuantity)
          throw Exception(
            'كمية المرتجع تتجاوز الكمية الأصلية للصنف ${item.productName}',
          );
        total += item.unitPrice * item.quantity;
      }
      final id = await db.returnsDao.insertReturn(
        ReturnsCompanion.insert(
          returnNumber: returnNumber,
          type: type,
          saleId: Value(saleId),
          purchaseId: Value(purchaseId),
          customerId: Value(customerId),
          supplierId: Value(supplierId),
          subtotal: Value(total),
          total: Value(total),
          reason: Value(reason),
          notes: Value(notes),
        ),
      );
      for (final item in items) {
        final product = await db.productsDao.getById(item.productId);
        if (product == null) throw Exception('المنتج غير موجود');
        final newStock = type == 'sale_return'
            ? product.stockQuantity + item.quantity
            : product.stockQuantity - item.quantity;
        if (newStock < 0)
          throw Exception('لا يمكن إرجاع المشتريات لأن المخزون الحالي لا يكفي');
        await db.productsDao.updateStock(product.id, newStock);
        await db.returnItemsDao.insertItem(
          ReturnItemsCompanion.insert(
            returnId: id,
            productId: item.productId,
            productName: item.productName,
            barcode: item.barcode,
            unitPrice: Value(item.unitPrice),
            quantity: Value(item.quantity),
            total: Value(item.unitPrice * item.quantity),
          ),
        );
        await db.stockMovementsDao.insertMovement(
          StockMovementsCompanion.insert(
            productId: item.productId,
            type: type,
            quantity: Value(
              type == 'sale_return' ? item.quantity : -item.quantity,
            ),
            balanceAfter: Value(newStock),
            referenceId: Value(id),
            referenceNumber: Value(returnNumber),
            notes: Value('مرتجع $returnNumber'),
          ),
        );
      }
      if (type == 'sale_return' && customerId != null) {
        await db.customerTransactionsDao.insertTransaction(
          CustomerTransactionsCompanion.insert(
            customerId: customerId,
            saleId: Value(saleId),
            type: 'sale_return',
            amount: Value(-total),
            notes: Value('مرتجع $returnNumber'),
          ),
        );
      }
      if (type == 'purchase_return' && supplierId != null) {
        final supplier = await db.suppliersDao.getById(supplierId);
        if (supplier != null && supplier.currentBalance > 0) {
          final reduction = total > supplier.currentBalance
              ? supplier.currentBalance
              : total;
          await (db.update(
            db.suppliers,
          )..where((row) => row.id.equals(supplierId))).write(
            SuppliersCompanion(
              currentBalance: Value(supplier.currentBalance - reduction),
              updatedAt: Value(DateTime.now()),
            ),
          );
          await db.supplierTransactionsDao.insertTransaction(
            SupplierTransactionsCompanion.insert(
              supplierId: supplierId,
              type: 'purchase_return',
              amount: Value(-reduction),
              referenceId: Value(id),
              referenceType: const Value('return'),
              notes: Value('مرتجع $returnNumber'),
            ),
          );
        }
      }
      return id;
    });
  }
}
