import '../models/recruitment_models.dart';

/// Узагальнене сховище з імітованою затримкою мережі.
class AsyncRepository<T extends Identifiable> {
  AsyncRepository({this.delay = const Duration(milliseconds: 500)});
  final Duration delay;
  final Map<String, T> _items = <String, T>{};

  Future<T?> load(String id) async {
    await Future<void>.delayed(delay);
    return _items[id];
  }

  Future<void> save(T item) async {
    await Future<void>.delayed(delay);
    _items[item.id] = item;
  }

  Future<void> delete(String id) async {
    await Future<void>.delayed(delay);
    _items.remove(id);
  }

  Future<List<T>> getAll() async {
    await Future<void>.delayed(delay);
    return _items.values.toList();
  }

  /// Лише для навчальної демонстрації: синхронний стан до завершення Future.
  bool containsSynchronously(String id) => _items.containsKey(id);
}
