import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/pdf_item.dart';

class RecentStore extends ChangeNotifier {
  RecentStore._();

  static final RecentStore instance = RecentStore._();

  static const String _key = 'recent_pdfs_v1';
  static const int _maxItems = 30;

  final List<PdfItem> _items = [];
  bool _loaded = false;

  List<PdfItem> get items => List.unmodifiable(_items);

  Future<void> load() async {
    if (_loaded) return;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_key) ?? const [];
    _items
      ..clear()
      ..addAll(
        raw.map(PdfItem.decode).where((item) => !item.isEmpty),
      );
    _loaded = true;
  }

  Future<void> add(PdfItem item) async {
    if (item.isEmpty) return;
    _items.removeWhere((e) => e.path == item.path);
    _items.insert(0, item);
    if (_items.length > _maxItems) {
      _items.removeRange(_maxItems, _items.length);
    }
    await _persist();
    notifyListeners();
  }

  Future<void> remove(String path) async {
    _items.removeWhere((e) => e.path == path);
    await _persist();
    notifyListeners();
  }

  Future<void> clear() async {
    _items.clear();
    await _persist();
    notifyListeners();
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _key,
      _items.map((e) => e.encode()).toList(growable: false),
    );
  }
}
