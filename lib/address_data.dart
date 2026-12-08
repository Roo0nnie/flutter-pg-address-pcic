import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart' show FlutterError;
import 'package:flutter/services.dart';

class AddressData {
  static const _localDataDirectory = 'lib/data';
  static const _packageDataDirectory = 'packages/ph_address_pcic/lib/data';
  static const _barangayShardDirectory = 'barangays';

  static List<dynamic>? provinces;
  static List<dynamic>? municipalities;
  static final Map<String, List<Map<String, dynamic>>> _barangayShardCache = {};
  static final Map<String, Future<void>> _barangayShardLoadFutures = {};
  static final Map<String, Map<String, List<Map<String, dynamic>>>>
      _barangaysByProvinceMunicipality = {};
  // provinceCode -> "regionNo|municipalityCode" -> barangay rows. Used for the
  // strict RegionNo + provinceCode + municipalityCode cascade.
  static final Map<String, Map<String, List<Map<String, dynamic>>>>
      _barangaysByProvinceRegionMunicipality = {};

  static String _codeKey(dynamic value) => value?.toString().trim() ?? '';

  static Future<String> _loadJsonFile(
    String fileName, {
    required bool isTest,
  }) {
    if (isTest) {
      return File('$_localDataDirectory/$fileName').readAsString();
    }

    return rootBundle.loadString('$_packageDataDirectory/$fileName');
  }

  static Future<Uint8List> _loadBinaryFile(
    String fileName, {
    required bool isTest,
  }) async {
    if (isTest) {
      return File('$_localDataDirectory/$fileName').readAsBytes();
    }

    final assetData = await rootBundle.load('$_packageDataDirectory/$fileName');

    return assetData.buffer.asUint8List(
      assetData.offsetInBytes,
      assetData.lengthInBytes,
    );
  }

  static List<Map<String, dynamic>> _decodeJsonRecords(String jsonText) {
    final decoded = json.decode(jsonText) as List<dynamic>;

    return decoded
        .map((record) => Map<String, dynamic>.from(record as Map))
        .toList(growable: false);
  }

  static Future<void> loadData() async {
    final isTest = Platform.environment.containsKey('FLUTTER_TEST');

    if (isTest) {
      provinces ??= _decodeJsonRecords(
          await _loadJsonFile('provinces.json', isTest: true));
      municipalities ??= _decodeJsonRecords(
        await _loadJsonFile('municipalities.json', isTest: true),
      );
    } else {
      provinces ??= _decodeJsonRecords(
        await _loadJsonFile('provinces.json', isTest: false),
      );
      municipalities ??= _decodeJsonRecords(
        await _loadJsonFile('municipalities.json', isTest: false),
      );
    }
  }

  static Future<void> loadBarangayShard(String provinceCode) async {
    final normalizedProvinceCode = provinceCode.trim();
    if (normalizedProvinceCode.isEmpty) {
      return;
    }

    final existingLoad = _barangayShardLoadFutures[normalizedProvinceCode];
    if (existingLoad != null) {
      await existingLoad;
      return;
    }

    final loadFuture = _loadBarangayShardInternal(normalizedProvinceCode);
    _barangayShardLoadFutures[normalizedProvinceCode] = loadFuture;

    try {
      await loadFuture;
    } catch (_) {
      _barangayShardLoadFutures.remove(normalizedProvinceCode);
      rethrow;
    }
  }

  static Future<void> _loadBarangayShardInternal(String provinceCode) async {
    if (_barangayShardCache.containsKey(provinceCode)) {
      return;
    }

    final isTest = Platform.environment.containsKey('FLUTTER_TEST');
    List<Map<String, dynamic>> shardRecords;
    try {
      final shardBytes = await _loadBinaryFile(
        '$_barangayShardDirectory/$provinceCode.json.gz',
        isTest: isTest,
      );
      shardRecords = _decodeJsonRecords(utf8.decode(gzip.decode(shardBytes)));
    } on PathNotFoundException {
      // No shard for this provinceCode: it has no barangay rows.
      shardRecords = const <Map<String, dynamic>>[];
    } on FlutterError {
      // Missing bundled asset (release mode): same as an empty shard.
      shardRecords = const <Map<String, dynamic>>[];
    }
    final byMunicipality = <String, List<Map<String, dynamic>>>{};
    final byRegionMunicipality = <String, List<Map<String, dynamic>>>{};

    for (final record in shardRecords) {
      final municipalityCode = record['municipalityCode'].toString();
      byMunicipality
          .putIfAbsent(
            municipalityCode,
            () => <Map<String, dynamic>>[],
          )
          .add(record);
      byRegionMunicipality
          .putIfAbsent(
            '${_codeKey(record['RegionNo'])}|${_codeKey(record['municipalityCode'])}',
            () => <Map<String, dynamic>>[],
          )
          .add(record);
    }

    _barangayShardCache[provinceCode] = shardRecords;
    _barangaysByProvinceMunicipality[provinceCode] = byMunicipality;
    _barangaysByProvinceRegionMunicipality[provinceCode] = byRegionMunicipality;
  }

  static List<Map<String, dynamic>> barangayRecordsForMunicipality(
    String provinceCode,
    String municipalityCode,
  ) {
    return _barangaysByProvinceMunicipality[provinceCode]?[municipalityCode] ??
        const <Map<String, dynamic>>[];
  }

  /// Strict barangay lookup: only rows whose `RegionNo`, `provinceCode` and
  /// `municipalityCode` all equal the given codes. Rows from other regional
  /// copies of the dataset are never returned. The province shard must be
  /// loaded first with [loadBarangayShard].
  static List<Map<String, dynamic>> barangayRecordsForRegionMunicipality(
    String regionNo,
    String provinceCode,
    String municipalityCode,
  ) {
    return _barangaysByProvinceRegionMunicipality[_codeKey(provinceCode)]
            ?['${_codeKey(regionNo)}|${_codeKey(municipalityCode)}'] ??
        const <Map<String, dynamic>>[];
  }

  /// Strict province lookup: rows whose `RegionNo` equals [regionNo].
  /// Call [loadData] first.
  static List<Map<String, dynamic>> provinceRecordsForRegion(String regionNo) {
    final key = _codeKey(regionNo);
    return [
      for (final record in provinces ?? const <dynamic>[])
        if (_codeKey(record['RegionNo']) == key)
          Map<String, dynamic>.from(record as Map),
    ];
  }

  /// Strict municipality lookup: rows whose `RegionNo` and `provinceCode` both
  /// match. Call [loadData] first.
  static List<Map<String, dynamic>> municipalityRecordsForProvince(
    String regionNo,
    String provinceCode,
  ) {
    final regionKey = _codeKey(regionNo);
    final provinceKey = _codeKey(provinceCode);
    return [
      for (final record in municipalities ?? const <dynamic>[])
        if (_codeKey(record['RegionNo']) == regionKey &&
            _codeKey(record['provinceCode']) == provinceKey)
          Map<String, dynamic>.from(record as Map),
    ];
  }

  static void clearBarangayCache() {
    _barangayShardCache.clear();
    _barangayShardLoadFutures.clear();
    _barangaysByProvinceMunicipality.clear();
    _barangaysByProvinceRegionMunicipality.clear();
  }

  static bool hasBarangayShardLoaded(String provinceCode) {
    return _barangayShardCache.containsKey(provinceCode.trim());
  }

  static List<Map<String, dynamic>> barangayShardRecords(String provinceCode) {
    return _barangayShardCache[provinceCode.trim()] ??
        const <Map<String, dynamic>>[];
  }

  static Future<void> preloadBarangayShards(
      Iterable<String> provinceCodes) async {
    for (final provinceCode in provinceCodes) {
      await loadBarangayShard(provinceCode);
    }
  }
}
