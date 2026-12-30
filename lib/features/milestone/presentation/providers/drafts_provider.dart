import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:healing_milestones/core/models/draft_model.dart';
import 'package:healing_milestones/features/auth/data/auth_provider.dart';

final draftsProvider = NotifierProvider<DraftsNotifier, List<DraftModel>>(() {
  return DraftsNotifier();
});

class DraftsNotifier extends Notifier<List<DraftModel>> {
  String? _userId;

  String? _resolveUserId() => _userId ?? ref.read(currentUserProvider)?.userId;

  String _keyFor(String userId) => 'saved_drafts_$userId';

  @override
  List<DraftModel> build() {
    _userId = ref.watch(currentUserProvider.select((u) => u?.userId));
    _loadDrafts(_userId);
    return [];
  }

  List<DraftModel> _decodeDrafts(SharedPreferences prefs, String userId) {
    final draftsJson = prefs.getStringList(_keyFor(userId)) ?? [];
    final loaded = <DraftModel>[];
    for (final raw in draftsJson) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          loaded.add(DraftModel.fromMap(decoded));
        } else if (decoded is Map) {
          loaded.add(DraftModel.fromMap(Map<String, dynamic>.from(decoded)));
        }
      } catch (e) {
        debugPrint('Skipping malformed draft entry: $e');
      }
    }
    loaded.sort((a, b) => b.lastSaved.compareTo(a.lastSaved));
    return loaded;
  }

  Future<void> _loadDrafts(String? userId) async {
    if (userId == null) {
      state = [];
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_resolveUserId() != userId) return;
      state = _decodeDrafts(prefs, userId);
    } catch (e) {
      debugPrint('Error loading drafts: $e');
    }
  }

  Future<bool> saveDraft(DraftModel draft) async {
    final userId = _resolveUserId();
    if (userId == null) return false;

    try {
      final prefs = await SharedPreferences.getInstance();
      // Always merge against persisted drafts so an in-flight initial load
      // can never overwrite previously saved drafts with an empty list.
      final updatedDrafts = _decodeDrafts(prefs, userId);
      final index = updatedDrafts.indexWhere((d) => d.id == draft.id);

      if (index >= 0) {
        updatedDrafts[index] = draft;
      } else {
        updatedDrafts.insert(0, draft);
      }

      updatedDrafts.sort((a, b) => b.lastSaved.compareTo(a.lastSaved));

      final draftsJson =
          updatedDrafts.map((d) => jsonEncode(d.toMap())).toList();
      final ok = await prefs.setStringList(_keyFor(userId), draftsJson);
      if (_resolveUserId() == userId) {
        state = updatedDrafts;
      }
      return ok;
    } catch (e) {
      debugPrint('Error saving draft: $e');
      return false;
    }
  }

  Future<void> deleteDraft(String id) async {
    final userId = _resolveUserId();
    if (userId == null) return;

    try {
      final prefs = await SharedPreferences.getInstance();
      final updatedDrafts = _decodeDrafts(prefs, userId)
        ..removeWhere((d) => d.id == id);

      final draftsJson =
          updatedDrafts.map((d) => jsonEncode(d.toMap())).toList();
      await prefs.setStringList(_keyFor(userId), draftsJson);
      if (_resolveUserId() == userId) {
        state = updatedDrafts;
      }
    } catch (e) {
      debugPrint('Error deleting draft: $e');
    }
  }

  Future<void> deleteDrafts(Set<String> ids) async {
    final userId = _resolveUserId();
    if (userId == null || ids.isEmpty) return;

    try {
      final prefs = await SharedPreferences.getInstance();
      final updatedDrafts = _decodeDrafts(prefs, userId)
        ..removeWhere((d) => ids.contains(d.id));

      final draftsJson =
          updatedDrafts.map((d) => jsonEncode(d.toMap())).toList();
      await prefs.setStringList(_keyFor(userId), draftsJson);
      if (_resolveUserId() == userId) {
        state = updatedDrafts;
      }
    } catch (e) {
      debugPrint('Error deleting drafts: $e');
    }
  }
}
