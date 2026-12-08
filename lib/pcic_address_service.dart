import 'address_data.dart';

/// Offline helpers for PCIC `RegionNo`-based province, municipality, and
/// barangay cascades.
///
/// The cascade is strict and driven only by the codes stored in the data:
///
/// * provinces: rows where `RegionNo` equals the selected region;
/// * municipalities: rows where `RegionNo` and `provinceCode` match;
/// * barangays: rows where `RegionNo`, `provinceCode` and `municipalityCode`
///   all match.
///
/// There is no fallback to other regional copies of the dataset, no name based
/// "context" matching and no `isActive` filtering. Names are returned as stored
/// and an unmatched selection yields an empty list. Results are ordered by
/// numeric code. The services are stateless, so a caller that keeps selection
/// state must clear the municipality and barangay when the province changes and
/// the barangay when the municipality changes.
class PcicAddressService {
  static String? _normalizeValue(dynamic value) {
    final normalized = value?.toString().trim();
    if (normalized == null || normalized.isEmpty || normalized == 'NULL') {
      return null;
    }

    return normalized;
  }

  static String? _normalizeRegionSubCode(dynamic value) {
    return _normalizeValue(value)?.toUpperCase();
  }

  static String? _getEffectiveRegionSubCode(Map<String, dynamic>? record) {
    if (record == null) {
      return null;
    }

    final rawRegion = _normalizeRegionSubCode(record['region']);
    if (rawRegion == '3A') {
      return '3A';
    }

    return _normalizeRegionSubCode(record['regionSubCode']);
  }

  static bool _matchesRegionOption(
    Map<String, dynamic> record,
    String regionNo, {
    String? regionOption,
  }) {
    final normalizedRegionOption = _normalizeRegionSubCode(regionOption);
    if (normalizedRegionOption == null || normalizedRegionOption == regionNo) {
      return true;
    }

    return _getEffectiveRegionSubCode(record) == normalizedRegionOption;
  }

  /// Returns the available PCIC `regionNo` values and any special region
  /// options, such as `3A`.
  static Future<List<Map<String, dynamic>>> getRegionNumbers() async {
    await AddressData.loadData();

    final regions = <String, Set<String>>{};

    for (final province in AddressData.provinces ?? const []) {
      final regionNo = _normalizeValue(province['RegionNo']);
      if (regionNo == null) {
        continue;
      }

      final provinceRecord = Map<String, dynamic>.from(province);
      final regionOptions = regions.putIfAbsent(regionNo, () => {regionNo});
      if (_getEffectiveRegionSubCode(provinceRecord) == '3A') {
        regionOptions.add('3A');
      }
    }

    final sortedRegions = regions.entries
        .map((entry) => {
              'regionNo': entry.key,
              'regionOptions': [
                entry.key,
                ...entry.value.where((option) => option != entry.key).toList()
                  ..sort(),
              ],
            })
        .toList();
    sortedRegions.sort(
      (a, b) => int.parse(a['regionNo'].toString()).compareTo(
        int.parse(b['regionNo'].toString()),
      ),
    );

    return sortedRegions;
  }

  /// Returns the selectable region options for a PCIC `regionNo`.
  static Future<List<Map<String, dynamic>>> getRegionOptions({
    required String regionNo,
  }) async {
    final regions = await getRegionNumbers();
    final normalizedRegionNo = _normalizeValue(regionNo);
    if (normalizedRegionNo == null) {
      return [];
    }

    for (final region in regions) {
      if (region['regionNo'] != normalizedRegionNo) {
        continue;
      }

      final regionOptions =
          List<String>.from(region['regionOptions'] as List<dynamic>);

      return regionOptions
          .map(
            (option) => {
              'regionNo': normalizedRegionNo,
              'regionOption': option,
              'label': option,
              'isSpecialRegion': option != normalizedRegionNo,
            },
          )
          .toList();
    }

    return [];
  }

  static int _compareByCode(
      Map<String, dynamic> a, Map<String, dynamic> b, String key) {
    final left = a[key]?.toString().trim() ?? '';
    final right = b[key]?.toString().trim() ?? '';
    final leftNumber = int.tryParse(left);
    final rightNumber = int.tryParse(right);
    if (leftNumber != null && rightNumber != null) {
      return leftNumber.compareTo(rightNumber);
    }
    return left.compareTo(right);
  }

  static Map<String, dynamic>? _findProvince({
    required String regionNo,
    required String provinceCode,
    String? provinceId,
  }) {
    for (final province in AddressData.provinceRecordsForRegion(regionNo)) {
      if (_normalizeValue(province['provinceCode']) != provinceCode) {
        continue;
      }
      if (provinceId != null &&
          _normalizeValue(province['ProvinceID']) != provinceId) {
        continue;
      }
      return province;
    }

    return null;
  }

  static Map<String, dynamic>? _findMunicipality({
    required String regionNo,
    required String provinceCode,
    required String municipalityCode,
    String? municipalityId,
  }) {
    for (final municipality
        in AddressData.municipalityRecordsForProvince(regionNo, provinceCode)) {
      if (_normalizeValue(municipality['municipalityCode']) !=
          municipalityCode) {
        continue;
      }
      if (municipalityId != null &&
          _normalizeValue(municipality['MunicipalityID']) != municipalityId) {
        continue;
      }
      return municipality;
    }

    return null;
  }

  /// Returns provinces for a PCIC `regionNo`: the rows whose `RegionNo` equals
  /// [regionNo].
  ///
  /// Pass [regionOption] to narrow duplicate region-number entries such as
  /// `3A`.
  static Future<List<Map<String, dynamic>>> getProvinces({
    required String regionNo,
    String? regionOption,
  }) async {
    await AddressData.loadData();

    final normalizedRegionNo = _normalizeValue(regionNo);
    final normalizedRegionOption = _normalizeRegionSubCode(regionOption);
    if (normalizedRegionNo == null) {
      return [];
    }

    final provinces = <Map<String, dynamic>>[];
    for (final provinceRecord
        in AddressData.provinceRecordsForRegion(normalizedRegionNo)) {
      if (!_matchesRegionOption(
        provinceRecord,
        normalizedRegionNo,
        regionOption: normalizedRegionOption,
      )) {
        continue;
      }

      provinces.add({
        'provinceId': _normalizeValue(provinceRecord['ProvinceID']),
        'regionNo': normalizedRegionNo,
        'regionOption': normalizedRegionOption ?? normalizedRegionNo,
        'provinceCode': _normalizeValue(provinceRecord['provinceCode']),
        'provinceName': provinceRecord['provinceName']?.toString(),
        'regionCode': _normalizeValue(provinceRecord['regionCode']),
        'regionSubCode': _getEffectiveRegionSubCode(provinceRecord),
      });
    }

    provinces.sort((a, b) => _compareByCode(a, b, 'provinceCode'));
    return provinces;
  }

  /// Returns municipalities for the selected PCIC province: the rows whose
  /// `RegionNo` and `provinceCode` both match.
  ///
  /// Pass [provinceId] to require that the selected province row (same
  /// `RegionNo` and [provinceCode]) has that `ProvinceID`; otherwise the result
  /// is empty.
  static Future<List<Map<String, dynamic>>> getMunicipalities({
    required String regionNo,
    required String provinceCode,
    String? provinceId,
  }) async {
    await AddressData.loadData();

    final normalizedRegionNo = _normalizeValue(regionNo);
    final normalizedProvinceCode = _normalizeValue(provinceCode);
    final normalizedProvinceId = _normalizeValue(provinceId);
    if (normalizedRegionNo == null || normalizedProvinceCode == null) {
      return [];
    }

    final province = _findProvince(
      regionNo: normalizedRegionNo,
      provinceCode: normalizedProvinceCode,
      provinceId: normalizedProvinceId,
    );
    if (normalizedProvinceId != null && province == null) {
      return [];
    }

    final municipalities = <Map<String, dynamic>>[];
    for (final record in AddressData.municipalityRecordsForProvince(
      normalizedRegionNo,
      normalizedProvinceCode,
    )) {
      municipalities.add({
        'provinceId': _normalizeValue(province?['ProvinceID']),
        'municipalityId': _normalizeValue(record['MunicipalityID']),
        'regionNo': normalizedRegionNo,
        'provinceCode': normalizedProvinceCode,
        'provinceName': _normalizeValue(record['provinceName']) ??
            _normalizeValue(province?['provinceName']),
        'municipalityCode': _normalizeValue(record['municipalityCode']),
        'municipalityName': record['municipalityName']?.toString(),
        'regionCode': _normalizeValue(record['regionCode']),
        'regionSubCode': _getEffectiveRegionSubCode(province) ??
            _getEffectiveRegionSubCode(record) ??
            _normalizeRegionSubCode(record['regionSubCode']),
      });
    }

    municipalities.sort((a, b) => _compareByCode(a, b, 'municipalityCode'));
    return municipalities;
  }

  /// Returns barangays for the selected PCIC municipality: the rows whose
  /// `RegionNo`, `provinceCode` and `municipalityCode` all match. Rows from
  /// other regional copies of the dataset are never borrowed.
  ///
  /// Pass [provinceId] and [municipalityId] to require that the selected
  /// province and municipality rows (same `RegionNo` and codes) have those ids;
  /// otherwise the result is empty.
  static Future<List<Map<String, dynamic>>> getBarangays({
    required String regionNo,
    required String provinceCode,
    required String municipalityCode,
    String? provinceId,
    String? municipalityId,
  }) async {
    await AddressData.loadData();

    final normalizedRegionNo = _normalizeValue(regionNo);
    final normalizedProvinceCode = _normalizeValue(provinceCode);
    final normalizedMunicipalityCode = _normalizeValue(municipalityCode);
    final normalizedProvinceId = _normalizeValue(provinceId);
    final normalizedMunicipalityId = _normalizeValue(municipalityId);
    if (normalizedRegionNo == null ||
        normalizedProvinceCode == null ||
        normalizedMunicipalityCode == null) {
      return [];
    }

    final province = _findProvince(
      regionNo: normalizedRegionNo,
      provinceCode: normalizedProvinceCode,
      provinceId: normalizedProvinceId,
    );
    final municipality = _findMunicipality(
      regionNo: normalizedRegionNo,
      provinceCode: normalizedProvinceCode,
      municipalityCode: normalizedMunicipalityCode,
      municipalityId: normalizedMunicipalityId,
    );
    if (normalizedProvinceId != null && province == null) {
      return [];
    }
    if (normalizedMunicipalityId != null && municipality == null) {
      return [];
    }

    await AddressData.loadBarangayShard(normalizedProvinceCode);

    final barangays = <Map<String, dynamic>>[];
    for (final record in AddressData.barangayRecordsForRegionMunicipality(
      normalizedRegionNo,
      normalizedProvinceCode,
      normalizedMunicipalityCode,
    )) {
      barangays.add({
        'provinceId': _normalizeValue(province?['ProvinceID']),
        'municipalityId': _normalizeValue(municipality?['MunicipalityID']),
        'barangayId': _normalizeValue(record['barangayID']),
        'regionNo': normalizedRegionNo,
        'provinceCode': normalizedProvinceCode,
        'provinceName': _normalizeValue(record['provinceName']),
        'municipalityCode': normalizedMunicipalityCode,
        'municipalityName': _normalizeValue(record['municipalityName']),
        'barangayCode': _normalizeValue(record['barangayCode']),
        'barangayName': record['barangayName']?.toString(),
        'regionCode': _normalizeValue(record['regionCode']),
        'regionSubCode': _getEffectiveRegionSubCode(province) ??
            _getEffectiveRegionSubCode(record) ??
            _normalizeRegionSubCode(record['regionSubCode']),
      });
    }

    barangays.sort((a, b) => _compareByCode(a, b, 'barangayCode'));
    return barangays;
  }

  /// Returns a complete PCIC address for the given code set.
  static Future<Map<String, String?>> getAddress({
    required String regionNo,
    required String provinceCode,
    required String municipalityCode,
    required String barangayCode,
  }) async {
    final normalizedRegionNo = _normalizeValue(regionNo);
    final normalizedProvinceCode = _normalizeValue(provinceCode);
    final normalizedMunicipalityCode = _normalizeValue(municipalityCode);
    final normalizedBarangayCode = _normalizeValue(barangayCode);

    if (normalizedRegionNo == null ||
        normalizedProvinceCode == null ||
        normalizedMunicipalityCode == null ||
        normalizedBarangayCode == null) {
      return {
        'regionNo': null,
        'regionCode': null,
        'regionSubCode': null,
        'provinceCode': null,
        'provinceName': null,
        'municipalityCode': null,
        'municipalityName': null,
        'barangayCode': null,
        'barangayName': null,
      };
    }

    final barangays = await getBarangays(
      regionNo: normalizedRegionNo,
      provinceCode: normalizedProvinceCode,
      municipalityCode: normalizedMunicipalityCode,
    );
    final matchedBarangay = barangays.cast<Map<String, dynamic>?>().firstWhere(
          (barangay) =>
              _normalizeValue(barangay?['barangayCode']) ==
              normalizedBarangayCode,
          orElse: () => null,
        );

    if (matchedBarangay == null) {
      return {
        'regionNo': null,
        'regionCode': null,
        'regionSubCode': null,
        'provinceCode': null,
        'provinceName': null,
        'municipalityCode': null,
        'municipalityName': null,
        'barangayCode': null,
        'barangayName': null,
      };
    }

    return {
      'regionNo': normalizedRegionNo,
      'regionCode': _normalizeValue(matchedBarangay['regionCode']),
      'regionSubCode': _normalizeValue(matchedBarangay['regionSubCode']),
      'provinceCode': normalizedProvinceCode,
      'provinceName': _normalizeValue(matchedBarangay['provinceName']),
      'municipalityCode': normalizedMunicipalityCode,
      'municipalityName': _normalizeValue(matchedBarangay['municipalityName']),
      'barangayCode': normalizedBarangayCode,
      'barangayName': _normalizeValue(matchedBarangay['barangayName']),
    };
  }
}
