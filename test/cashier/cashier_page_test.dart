import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mba_umi_pos/app/theme/app_theme.dart';
import 'package:mba_umi_pos/core/database/app_database.dart';
import 'package:mba_umi_pos/features/auth/presentation/auth_controller.dart';
import 'package:mba_umi_pos/features/cashier/presentation/cashier_page.dart';
import 'package:mba_umi_pos/features/products/domain/product_draft.dart';
import 'package:mba_umi_pos/features/products/domain/product_repository.dart';
import 'package:mba_umi_pos/features/products/presentation/product_providers.dart';

void main() {
  testWidgets('cashier adds a product and updates the mobile cart summary', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final now = DateTime(2026, 12, 23);
    final record = ProductRecord(
      product: Product(
        id: 'product-1',
        sku: 'ATK-001',
        name: 'Kertas A4',
        itemType: 'barang',
        categoryId: 'category-1',
        unitId: 'unit-1',
        costPrice: 45000,
        salePrice: 55000,
        stock: 5,
        minimumStock: 1,
        active: true,
        createdAt: now,
        updatedAt: now,
      ),
      categoryName: 'ATK',
      unitName: 'lembar',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          productRepositoryProvider.overrideWithValue(
            _FakeProductRepository(record),
          ),
          authProvider.overrideWith(() => _FakeAuthController()),
        ],
        child: MaterialApp(theme: AppTheme.light, home: const CashierPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Keranjang (0 item)'), findsOneWidget);
    await tester.tap(find.text('Kertas A4').first);
    await tester.pumpAndSettle();

    expect(find.text('Keranjang (1 item)'), findsOneWidget);
    expect(find.text('Rp 55.000'), findsWidgets);

    // Scan menu adds another item to cart
    await tester.tap(find.text('Scan'));
    await tester.pumpAndSettle();
    expect(find.text('Scan Pesanan Kasir'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Kode Barcode / SKU'),
      'ATK-001',
    );
    await tester.tap(find.text('Gunakan Kode'));
    await tester.pumpAndSettle();

    expect(find.text('Keranjang (2 item)'), findsOneWidget);

    // Open mobile cart and tap Hapus to clear cart
    await tester.tap(find.text('Lihat Keranjang'));
    await tester.pumpAndSettle();
    expect(find.text('Hapus'), findsOneWidget);

    await tester.tap(find.text('Hapus'));
    await tester.pumpAndSettle();
    expect(find.text('Keranjang masih kosong'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}

class _FakeAuthController extends AuthController {
  @override
  AuthState build() => const AuthState();
}

class _FakeProductRepository implements ProductRepository {
  _FakeProductRepository(this.record);

  final ProductRecord record;

  @override
  Future<void> createCategory(String name) async {}

  @override
  Future<ProductRecord?> findActiveProductByCode(String code) async => record;

  @override
  Future<List<Category>> getCategories() async => [];

  @override
  Future<List<Unit>> getUnits() async => [];

  @override
  Future<void> ensureDefaults() async {}

  @override
  Future<void> save(ProductDraft draft) async {}

  @override
  Future<void> setActive(String id, bool active) async {}

  @override
  Future<void> adjustStock({
    required String productId,
    required int quantityChange,
    required String reason,
    required String actorId,
  }) async {}

  @override
  Stream<List<ProductRecord>> watchProducts({
    required String search,
    required bool includeInactive,
  }) {
    final matches =
        search.isEmpty ||
        record.product.name.toLowerCase().contains(search.toLowerCase()) ||
        record.product.sku.toLowerCase().contains(search.toLowerCase());
    return Stream.value(matches ? [record] : []);
  }
}
