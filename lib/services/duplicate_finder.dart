import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';

import '../models/duplicate_group.dart';
import '../models/storage_item.dart';

class DuplicateScanCancelled implements Exception {
  const DuplicateScanCancelled();
}

class DuplicateFinder {
  static const int _partialHashBytes = 1024 * 1024;
  static const int _workers = 3;

  static Future<List<DuplicateGroup>> find(
    List<StorageItem> files, {
    void Function(String status)? onStatus,
    bool Function()? isCancelled,
  }) async {
    onStatus?.call('正在按文件大小分组…');
    final sameSize =
        _group(files.where((file) => file.bytes > 0), (file) => file.bytes)
            .values
            .where((group) => group.length > 1)
            .expand((group) => group)
            .toList();
    if (sameSize.isEmpty) return [];

    final partial = await _hashItems(
      sameSize,
      partial: true,
      onStatus: onStatus,
      isCancelled: isCancelled,
      stage: '快速比对',
    );
    final partialCandidates = _group(partial, (item) => item.hash).values
        .where((group) => group.length > 1)
        .expand((group) => group)
        .map((item) => item.file)
        .toList();
    if (partialCandidates.isEmpty) return [];

    final full = await _hashItems(
      partialCandidates,
      partial: false,
      onStatus: onStatus,
      isCancelled: isCancelled,
      stage: '精确校验',
    );
    final groups = _group(full, (item) => item.hash).values
        .where((group) => group.length > 1)
        .map((group) {
          final sorted = group.map((item) => item.file).toList()
            ..sort((a, b) => a.displayPath.compareTo(b.displayPath));
          return DuplicateGroup(hash: group.first.hash, files: sorted);
        })
        .toList();
    groups.sort((a, b) => b.wastedBytes.compareTo(a.wastedBytes));
    return groups;
  }

  static Future<List<_HashedItem>> _hashItems(
    List<StorageItem> items, {
    required bool partial,
    required String stage,
    void Function(String status)? onStatus,
    bool Function()? isCancelled,
  }) async {
    onStatus?.call('正在$stage ${items.length} 个文件…');
    final results = List<_HashedItem?>.filled(items.length, null);
    int cursor = 0;
    int completed = 0;

    Future<void> worker() async {
      while (true) {
        if (isCancelled?.call() ?? false) throw const DuplicateScanCancelled();
        if (cursor >= items.length) return;
        final index = cursor++;
        final item = items[index];
        String? hash;
        try {
          final file = await item.resolveOriginalFile();
          if (file != null && await file.exists()) {
            hash = await _hashFile(
              file,
              partial ? math.min(_partialHashBytes, item.bytes) : null,
            );
          }
        } catch (_) {
          hash = null;
        }
        if (hash != null) results[index] = _HashedItem(item, hash);
        completed++;
        if (completed % 5 == 0 || completed == items.length) {
          onStatus?.call('正在$stage：$completed/${items.length}');
        }
      }
    }

    await Future.wait(List.generate(_workers, (_) => worker()));
    return results.whereType<_HashedItem>().toList();
  }

  static Future<String> _hashFile(File file, int? maxBytes) async {
    final stream = maxBytes == null
        ? file.openRead()
        : file.openRead(0, maxBytes == 0 ? null : maxBytes);
    final digest = await md5.bind(stream).single;
    return digest.toString();
  }

  static Map<K, List<T>> _group<T, K>(Iterable<T> values, K Function(T) key) {
    final result = <K, List<T>>{};
    for (final value in values) {
      result.putIfAbsent(key(value), () => []).add(value);
    }
    return result;
  }
}

class _HashedItem {
  const _HashedItem(this.file, this.hash);
  final StorageItem file;
  final String hash;
}
