import '../../../core/database/app_database.dart';
import 'product_draft.dart';

class ProductRecord {
  const ProductRecord({
    required this.product,
    required this.categoryName,
    required this.unitName,
  });

  final Product product;
  final String categoryName;
  final String unitName;
}

abstract interface class ProductRepository {
  Stream<List<ProductRecord>> watchProducts({
    required String search,
    required bool includeInactive,
  });

  Future<List<Category>> getCategories();

  Future<List<Unit>> getUnits();

  Future<ProductRecord?> findActiveProductByCode(String code);

  Future<void> ensureDefaults();

  Future<void> save(ProductDraft draft);

  Future<void> setActive(String id, bool active);

  Future<void> adjustStock({
    required String productId,
    required int quantityChange,
    required String reason,
    required String actorId,
  });

  Future<void> createCategory(String name);
}
