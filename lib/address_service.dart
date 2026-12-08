// address_service.dart
import 'address_data.dart';

/// PSA-style lookups keyed by `provinceCode`.
///
/// The bundled data holds one copy of the national list per PCIC `RegionNo`,
/// and the same `provinceCode` can name different places in different copies.
/// Every cascade method therefore accepts an optional `regionNo`. When it is
/// passed the lookup is strict: only rows whose `RegionNo` and parent codes all
/// match are returned (no cross-region rows, no de-duplication, ordered by
/// numeric code, names as stored). When it is omitted the legacy behaviour is
/// kept unchanged for backward compatibility, which mixes every regional copy.
/// Prefer passing `regionNo`.
class AddressService {
  static String? _normalizeCode(dynamic value) {
    final normalized = value?.toString().trim();
    return normalized == null || normalized.isEmpty ? null : normalized;
  }

  static int _compareByCode(
    Map<String, dynamic> a,
    Map<String, dynamic> b,
    String key,
  ) {
    final left = a[key]?.toString().trim() ?? '';
    final right = b[key]?.toString().trim() ?? '';
    final leftNumber = int.tryParse(left);
    final rightNumber = int.tryParse(right);
    if (leftNumber != null && rightNumber != null) {
      return leftNumber.compareTo(rightNumber);
    }
    return left.compareTo(right);
  }

  static Map<String, dynamic>? _findStrictProvince(
    String regionNo,
    String provinceCode,
  ) {
    for (final province in AddressData.provinceRecordsForRegion(regionNo)) {
      if (province['provinceCode'].toString().trim() == provinceCode) {
        return province;
      }
    }
    return null;
  }

  static Map<String, dynamic> _strictProvinceRow(Map<String, dynamic> p) => {
        'provinceCode': p['provinceCode'],
        'provinceName': p['provinceName'],
        'regionCode': p['regionCode'],
        'regionSubCode': _getEffectiveRegionSubCode(p),
        'regionNo': p['RegionNo'].toString(),
      };

  /// Strict provinces for a PCIC `RegionNo`: rows where `RegionNo == regionNo`,
  /// ordered by numeric `provinceCode`, names as stored.
  static Future<List<Map<String, dynamic>>> getProvincesByRegionNo({
    required String regionNo,
  }) async {
    await AddressData.loadData();
    final normalizedRegionNo = _normalizeCode(regionNo);
    if (normalizedRegionNo == null) {
      return [];
    }

    return AddressData.provinceRecordsForRegion(normalizedRegionNo)
        .map(_strictProvinceRow)
        .toList()
      ..sort((a, b) => _compareByCode(a, b, 'provinceCode'));
  }

  static String? _sanitizeRegionValue(dynamic value) {
    final sanitized = value?.toString().trim().toUpperCase();
    if (sanitized == null || sanitized.isEmpty || sanitized == 'NULL') {
      return null;
    }

    return sanitized;
  }

  static String? _getEffectiveRegionSubCode(Map<String, dynamic>? record) {
    if (record == null) {
      return null;
    }

    final rawRegion = _sanitizeRegionValue(record['region']);
    if (rawRegion == '3A') {
      return 'III-A';
    }

    return _sanitizeRegionValue(record['regionSubCode']);
  }

  static Map<String, dynamic>? _findProvinceByCode(
    String provinceCode, {
    String? regionCode,
  }) {
    if (AddressData.provinces == null) {
      return null;
    }

    for (final province in AddressData.provinces!) {
      final matchesProvinceCode =
          province['provinceCode'].toString() == provinceCode;
      final matchesRegionCode =
          regionCode == null || province['regionCode'].toString() == regionCode;

      if (matchesProvinceCode && matchesRegionCode) {
        return Map<String, dynamic>.from(province);
      }
    }

    return null;
  }

  /// Get provinces by region subcode.
  ///
  /// Pass [regionNo] to additionally require `RegionNo == regionNo`; the result
  /// is then strict (no de-duplication, ordered by numeric `provinceCode`).
  static Future<List<Map<String, dynamic>>> getProvincesByRegion({
    required String regionSubCode,
    String? regionNo,
  }) async {
    await AddressData.loadData();

    final normalizedRegionSubCode = _sanitizeRegionValue(regionSubCode);
    final normalizedRegionNo = _normalizeCode(regionNo);
    if (normalizedRegionNo != null) {
      return AddressData.provinceRecordsForRegion(normalizedRegionNo)
          .where((p) =>
              normalizedRegionSubCode != null &&
              _getEffectiveRegionSubCode(p) == normalizedRegionSubCode)
          .map(_strictProvinceRow)
          .toList()
        ..sort((a, b) => _compareByCode(a, b, 'provinceCode'));
    }

    final filteredProvinces = AddressData.provinces?.where((p) {
          final effectiveRegionSubCode =
              _getEffectiveRegionSubCode(Map<String, dynamic>.from(p));
          return normalizedRegionSubCode != null &&
              effectiveRegionSubCode == normalizedRegionSubCode;
        }).toList() ??
        [];

    // Get distinct provinces by provinceCode
    final distinctProvinces = <String, Map<String, dynamic>>{};
    for (var province in filteredProvinces) {
      final code = province['provinceCode'].toString();
      if (!distinctProvinces.containsKey(code)) {
        distinctProvinces[code] = {
          'provinceCode': province['provinceCode'],
          'provinceName': province['provinceName'],
          'regionCode': province['regionCode'],
          'regionSubCode':
              _getEffectiveRegionSubCode(Map<String, dynamic>.from(province)),
        };
      }
    }

    return distinctProvinces.values.toList()
      ..sort((a, b) =>
          a['provinceName'].toString().compareTo(b['provinceName'].toString()));
  }

  /// Get municipalities by province code.
  ///
  /// Pass [regionNo] for the strict cascade: rows where `RegionNo` and
  /// `provinceCode` both match (no de-duplication, ordered by numeric
  /// `municipalityCode`, names as stored).
  static Future<List<Map<String, dynamic>>> getMunicipalitiesByProvince({
    required String provinceCode,
    String? regionNo,
  }) async {
    await AddressData.loadData();

    final normalizedRegionNo = _normalizeCode(regionNo);
    if (normalizedRegionNo != null) {
      final normalizedProvinceCode = _normalizeCode(provinceCode);
      if (normalizedProvinceCode == null) {
        return [];
      }
      final province =
          _findStrictProvince(normalizedRegionNo, normalizedProvinceCode);
      final subCode = _getEffectiveRegionSubCode(province);

      return AddressData.municipalityRecordsForProvince(
        normalizedRegionNo,
        normalizedProvinceCode,
      )
          .map((m) => <String, dynamic>{
                'municipalityCode': m['municipalityCode'],
                'municipalityName': m['municipalityName'],
                'provinceCode': m['provinceCode'],
                'provinceName': m['provinceName'],
                'regionCode': m['regionCode'],
                'regionSubCode': subCode ?? m['regionSubCode'],
                'regionNo': m['RegionNo'].toString(),
              })
          .toList()
        ..sort((a, b) => _compareByCode(a, b, 'municipalityCode'));
    }

    final filteredMunicipalities = AddressData.municipalities?.where((m) {
          return m['provinceCode'].toString() == provinceCode;
        }).toList() ??
        [];
    final provinceRegionCode = filteredMunicipalities.isNotEmpty
        ? filteredMunicipalities.first['regionCode'].toString()
        : null;
    final province = _findProvinceByCode(
      provinceCode,
      regionCode: provinceRegionCode,
    );
    final effectiveRegionSubCode = _getEffectiveRegionSubCode(province);

    // Get distinct municipalities by municipalityCode
    final distinctMunicipalities = <String, Map<String, dynamic>>{};
    for (var municipality in filteredMunicipalities) {
      final code = municipality['municipalityCode'].toString();
      final key = '$provinceCode-$code';
      if (!distinctMunicipalities.containsKey(key)) {
        distinctMunicipalities[key] = {
          'municipalityCode': municipality['municipalityCode'],
          'municipalityName': municipality['municipalityName'],
          'provinceCode': municipality['provinceCode'],
          'provinceName': municipality['provinceName'],
          'regionCode': municipality['regionCode'],
          'regionSubCode':
              effectiveRegionSubCode ?? municipality['regionSubCode'],
        };
      }
    }

    return distinctMunicipalities.values.toList()
      ..sort((a, b) => a['municipalityName']
          .toString()
          .compareTo(b['municipalityName'].toString()));
  }

  /// Get barangays by municipality code.
  ///
  /// Pass [regionNo] for the strict cascade: rows where `RegionNo`,
  /// `provinceCode` and `municipalityCode` all match. Rows from other regional
  /// copies are never borrowed, rows are not de-duplicated, ordered by numeric
  /// `barangayCode`, names as stored.
  static Future<List<Map<String, dynamic>>> getBarangaysByMunicipality({
    required String provinceCode,
    required String municipalityCode,
    String? regionNo,
  }) async {
    await AddressData.loadData();
    await AddressData.loadBarangayShard(provinceCode);

    final normalizedRegionNo = _normalizeCode(regionNo);
    if (normalizedRegionNo != null) {
      final province = _findStrictProvince(
        normalizedRegionNo,
        provinceCode.trim(),
      );
      final subCode = _getEffectiveRegionSubCode(province);

      return AddressData.barangayRecordsForRegionMunicipality(
        normalizedRegionNo,
        provinceCode,
        municipalityCode,
      )
          .map((b) => <String, dynamic>{
                'barangayCode': b['barangayCode'].toString(),
                'barangayName': b['barangayName'].toString(),
                'municipalityCode': b['municipalityCode'].toString(),
                'municipalityName': b['municipalityName'].toString(),
                'provinceCode': b['provinceCode'].toString(),
                'provinceName': b['provinceName'].toString(),
                'regionCode': b['regionCode'].toString(),
                'regionSubCode': subCode ?? b['regionSubCode'],
                'regionNo': b['RegionNo'].toString(),
              })
          .toList()
        ..sort((a, b) => _compareByCode(a, b, 'barangayCode'));
    }

    final filteredBarangays = AddressData.barangayRecordsForMunicipality(
      provinceCode,
      municipalityCode,
    );
    final provinceRegionCode = filteredBarangays.isNotEmpty
        ? filteredBarangays.first['regionCode'].toString()
        : null;
    final province = _findProvinceByCode(
      provinceCode,
      regionCode: provinceRegionCode,
    );
    final effectiveRegionSubCode = _getEffectiveRegionSubCode(province);
    final distinctBarangays = <String, Map<String, dynamic>>{};

    for (final barangay in filteredBarangays) {
      final barangayRecord = {
        'barangayCode': barangay['barangayCode'].toString(),
        'barangayName': barangay['barangayName'].toString(),
        'municipalityCode': barangay['municipalityCode'].toString(),
        'municipalityName': barangay['municipalityName'].toString(),
        'provinceCode': barangay['provinceCode'].toString(),
        'provinceName': barangay['provinceName'].toString(),
        'regionCode': barangay['regionCode'].toString(),
        'regionSubCode': effectiveRegionSubCode ?? barangay['regionSubCode'],
      };

      final normalizedBarangayName =
          _sanitizeRegionValue(barangayRecord['barangayName']) ??
              barangayRecord['barangayName'].toString();
      distinctBarangays.putIfAbsent(
        normalizedBarangayName,
        () => barangayRecord,
      );
    }

    return distinctBarangays.values.toList()
      ..sort((a, b) =>
          a['barangayName'].toString().compareTo(b['barangayName'].toString()));
  }

  /// Original method - Get complete address by codes.
  ///
  /// Pass [regionNo] to resolve the address strictly inside that `RegionNo`
  /// (the returned map then also carries `regionNo`).
  static Future<Map<String, String?>> getAddress({
    required String provinceCode,
    required String municipalityCode,
    required String barangayCode,
    String? regionNo,
  }) async {
    await AddressData.loadData();
    await AddressData.loadBarangayShard(provinceCode);

    final normalizedRegionNo = _normalizeCode(regionNo);
    if (normalizedRegionNo != null) {
      Map<String, dynamic>? strictBarangay;
      for (final candidate in AddressData.barangayRecordsForRegionMunicipality(
        normalizedRegionNo,
        provinceCode,
        municipalityCode,
      )) {
        if (candidate['barangayCode'].toString() == barangayCode.trim()) {
          strictBarangay = candidate;
          break;
        }
      }

      if (strictBarangay == null) {
        return {
          'regionNo': null,
          'regionCode': null,
          'regionSubCode': null,
          'provinceName': null,
          'municipalityName': null,
          'barangayName': null,
        };
      }

      final province =
          _findStrictProvince(normalizedRegionNo, provinceCode.trim());

      return {
        'regionNo': normalizedRegionNo,
        'regionCode': strictBarangay['regionCode'].toString(),
        'regionSubCode': _getEffectiveRegionSubCode(province) ??
            strictBarangay['regionSubCode']?.toString(),
        'provinceName': strictBarangay['provinceName']?.toString(),
        'municipalityName': strictBarangay['municipalityName']?.toString(),
        'barangayName': strictBarangay['barangayName']?.toString(),
      };
    }

    Map<String, dynamic>? barangay;
    for (final candidate in AddressData.barangayRecordsForMunicipality(
      provinceCode,
      municipalityCode,
    )) {
      if (candidate['barangayCode'].toString() == barangayCode) {
        barangay = candidate;
        break;
      }
    }

    if (barangay == null) {
      return {
        'regionCode': null,
        'regionSubCode': null,
        'provinceName': null,
        'municipalityName': null,
        'barangayName': null,
      };
    }

    final regionCode = barangay['regionCode'].toString();

    final province = _findProvinceByCode(provinceCode, regionCode: regionCode);

    Map<String, dynamic>? municipality;
    for (final candidate in AddressData.municipalities ?? const []) {
      if (candidate['regionCode'].toString() == regionCode &&
          candidate['provinceCode'].toString() == provinceCode &&
          candidate['municipalityCode'].toString() == municipalityCode) {
        municipality = candidate;
        break;
      }
    }

    return {
      'regionCode': regionCode,
      'regionSubCode':
          _getEffectiveRegionSubCode(province) ?? barangay['regionSubCode'],
      'provinceName': province?['provinceName'] ?? barangay['provinceName'],
      'municipalityName':
          municipality?['municipalityName'] ?? barangay['municipalityName'],
      'barangayName': barangay['barangayName'],
    };
  }
}
