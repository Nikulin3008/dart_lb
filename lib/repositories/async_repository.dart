import '../models/recruitment_models.dart';

/// Узагальнене сховище з імітованою затримкою мережі.
class AsyncRepository<T extends Identifiable> {
  /// Створює сховище із затримкою [delay] для кожної операції.
  AsyncRepository({this.delay = const Duration(milliseconds: 500)});

  /// Імітована мережева затримка однієї операції.
  final Duration delay;
  final Map<String, T> _items = <String, T>{};

  /// Асинхронно завантажує сутність за [id] або `null`, якщо її немає.
  Future<T?> load(String id) async {
    await Future<void>.delayed(delay);
    return _items[id];
  }

  /// Асинхронно зберігає (або оновлює) сутність [item].
  Future<void> save(T item) async {
    await Future<void>.delayed(delay);
    _items[item.id] = item;
  }

  /// Асинхронно видаляє сутність за [id].
  Future<void> delete(String id) async {
    await Future<void>.delayed(delay);
    _items.remove(id);
  }

  /// Асинхронно повертає всі збережені сутності.
  Future<List<T>> getAll() async {
    await Future<void>.delayed(delay);
    return _items.values.toList();
  }

  /// Лише для навчальної демонстрації: синхронний стан до завершення Future.
  bool containsSynchronously(String id) => _items.containsKey(id);
}
