import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/custom_board_map.dart';

class CustomBoardService extends ChangeNotifier {
  static const String _storageKey = 'russian_millionaire_custom_boards_v1';

  String? _activeUserId;
  final List<CustomBoardMap> _boards = <CustomBoardMap>[];
  List<CustomBoardMap> get boards => List<CustomBoardMap>.unmodifiable(_boards);

  bool _loaded = false;
  bool get isLoaded => _loaded;

  String get _scopedKey {
    final uid = _activeUserId;
    if (uid == null || uid.isEmpty) return _storageKey;
    return '${_storageKey}_$uid';
  }

  Future<void> initialize({String? userId}) async {
    _activeUserId = userId;
    await _loadFromPrefs();
  }

  Future<void> setActiveUserId(String? userId) async {
    if (_activeUserId == userId && _loaded) return;
    _activeUserId = userId;
    await _loadFromPrefs();
  }

  Future<void> _loadFromPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_scopedKey);
    _boards.clear();
    if (raw != null && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as List<dynamic>;
        for (final item in decoded) {
          if (item is Map<String, dynamic>) {
            final board = CustomBoardMap.fromJson(item);
            if (board.id.isNotEmpty) {
              _boards.add(board);
            }
          }
        }
      } catch (_) {
        _boards.clear();
      }
    }
    _loaded = true;
    notifyListeners();
  }

  CustomBoardMap? boardById(String? id) {
    if (id == null) return null;
    for (final board in _boards) {
      if (board.id == id) return board;
    }
    return null;
  }

  Future<void> saveBoard(CustomBoardMap board) async {
    final normalized = board.copyWith(
      cityTitle: board.cityTitle.trim().isEmpty
          ? 'Мой город'
          : board.cityTitle.trim(),
      regionSubtitle: board.regionSubtitle.trim().isEmpty
          ? 'Пользовательское поле • 40 клеток'
          : board.regionSubtitle.trim(),
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    final idx = _boards.indexWhere((b) => b.id == normalized.id);
    if (idx >= 0) {
      _boards[idx] = normalized;
    } else {
      _boards.insert(0, normalized);
    }
    notifyListeners();
    await _persist();
  }

  Future<void> deleteBoard(String id) async {
    _boards.removeWhere((b) => b.id == id);
    notifyListeners();
    await _persist();
  }

  List<Map<String, dynamic>> exportBoardsJson() =>
      _boards.map((b) => b.toJson()).toList(growable: false);

  Future<int> importBoardsJson(List<dynamic> rawBoards) async {
    var imported = 0;
    for (final item in rawBoards) {
      if (item is Map<String, dynamic>) {
        final board = CustomBoardMap.fromJson(item);
        if (board.id.isNotEmpty) {
          await saveBoard(board);
          imported++;
        }
      }
    }
    return imported;
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(_boards.map((b) => b.toJson()).toList());
    await prefs.setString(_scopedKey, encoded);
  }
}
