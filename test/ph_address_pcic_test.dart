// ignore_for_file: avoid_print

import 'package:flutter_test/flutter_test.dart';
import 'package:ph_address_pcic/ph_address_pcic.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AddressService - Original getAddress method', () {
    test('returns the province regionSubCode for Aurora data', () async {
      final result = await AddressService.getAddress(
        provinceCode: '23',
        municipalityCode: '1',
        barangayCode: '1',
      );

      expect(result['provinceName'], 'Aurora');
      expect(result['municipalityName'], 'Baler');
      expect(result['barangayName'], 'BARANGAY I (POB.)');
      expect(result['regionCode'], '4');
      expect(result['regionSubCode'], 'III-A');
    });

    test('returns correct address from codes - Test 1', () async {
      final result = await AddressService.getAddress(
        provinceCode: '18',
        municipalityCode: '3',
        barangayCode: '5',
      );

      // Basic validation (ensure it loads properly)
      expect(result['barangayName'], isNotNull);
      expect(result['municipalityName'], isNotNull);
      expect(result['provinceName'], isNotNull);
      expect(result['regionCode'], isNotNull);

      print('Test 1 Result: $result');
    });

    test('returns correct address from codes - Test 2', () async {
      final result = await AddressService.getAddress(
        provinceCode: '25',
        municipalityCode: '2',
        barangayCode: '29',
      );

      // Basic validation (ensure it loads properly)
      expect(result['barangayName'], isNotNull);
      expect(result['municipalityName'], isNotNull);
      expect(result['provinceName'], isNotNull);
      expect(result['regionCode'], isNotNull);

      print('Test 2 Result: $result');
    });

    test('returns null values when codes not found', () async {
      final result = await AddressService.getAddress(
        provinceCode: '999',
        municipalityCode: '999',
        barangayCode: '999',
      );

      expect(result['barangayName'], null);
      expect(result['municipalityName'], null);
      expect(result['provinceName'], null);
      expect(result['regionCode'], null);
      expect(result['regionSubCode'], null);
    });
  });

  group('AddressService - getProvincesByRegion', () {
    test('returns provinces for III-A', () async {
      final provinces = await AddressService.getProvincesByRegion(
        regionSubCode: 'III-A',
      );

      expect(provinces, isNotEmpty);
      expect(
        provinces.map((province) => province['provinceName']),
        containsAll(['Aurora', 'Nueva Ecija']),
      );

      for (var province in provinces) {
        expect(province['regionSubCode'], 'III-A');
      }
    });

    test('keeps III-A provinces separate from III', () async {
      final provinces = await AddressService.getProvincesByRegion(
        regionSubCode: 'III',
      );

      expect(provinces, isNotEmpty);
      expect(
        provinces.map((province) => province['provinceName']),
        isNot(contains('Aurora')),
      );
      expect(
        provinces.map((province) => province['provinceName']),
        isNot(contains('Nueva Ecija')),
      );

      for (var province in provinces) {
        expect(province['regionSubCode'], 'III');
      }
    });

    test('returns provinces for Region I', () async {
      final provinces = await AddressService.getProvincesByRegion(
        regionSubCode: 'I',
      );

      expect(provinces, isNotEmpty);
      expect(provinces, isList);

      // Check that all returned provinces have Region I
      for (var province in provinces) {
        expect(province['regionSubCode'], 'I');
        expect(province['provinceCode'], isNotNull);
        expect(province['provinceName'], isNotNull);
      }

      print('\n=== Provinces in Region I ===');
      for (var province in provinces) {
        print(
            'Code: ${province['provinceCode']}, Name: ${province['provinceName']}');
      }
      print('Total provinces: ${provinces.length}');
    });

    test('returns provinces for Region II', () async {
      final provinces = await AddressService.getProvincesByRegion(
        regionSubCode: 'II',
      );

      expect(provinces, isNotEmpty);

      print('\n=== Provinces in Region II ===');
      for (var province in provinces) {
        print(
            'Code: ${province['provinceCode']}, Name: ${province['provinceName']}');
      }
      print('Total provinces: ${provinces.length}');
    });

    test('returns empty list for invalid region subcode', () async {
      final provinces = await AddressService.getProvincesByRegion(
        regionSubCode: 'INVALID',
      );

      expect(provinces, isEmpty);
      print('\n=== Invalid region returns empty list ===');
    });

    test('provinces are sorted alphabetically', () async {
      final provinces = await AddressService.getProvincesByRegion(
        regionSubCode: 'I',
      );

      if (provinces.length > 1) {
        for (var i = 0; i < provinces.length - 1; i++) {
          final current = provinces[i]['provinceName'].toString();
          final next = provinces[i + 1]['provinceName'].toString();
          expect(current.compareTo(next) <= 0, true,
              reason: 'Provinces should be sorted alphabetically');
        }
      }
    });
  });

  group('AddressService - getMunicipalitiesByProvince', () {
    test('returns province regionSubCode for Aurora municipalities', () async {
      final municipalities = await AddressService.getMunicipalitiesByProvince(
        provinceCode: '23',
      );

      expect(municipalities, isNotEmpty);

      for (var municipality in municipalities) {
        expect(municipality['regionSubCode'], 'III-A');
      }
    });

    test('returns municipalities for Abra (provinceCode: 1)', () async {
      final municipalities = await AddressService.getMunicipalitiesByProvince(
        provinceCode: '1',
      );

      expect(municipalities, isNotEmpty);

      // Verify all municipalities belong to the province
      for (var municipality in municipalities) {
        expect(municipality['provinceCode'], '1');
        expect(municipality['municipalityCode'], isNotNull);
        expect(municipality['municipalityName'], isNotNull);
      }

      print('\n=== Municipalities in Province Code 1 (Abra) ===');
      for (var municipality in municipalities) {
        print(
            'Code: ${municipality['municipalityCode']}, Name: ${municipality['municipalityName']}');
      }
      print('Total municipalities: ${municipalities.length}');
    });

    test('returns empty list for invalid province code', () async {
      final municipalities = await AddressService.getMunicipalitiesByProvince(
        provinceCode: '9999',
      );

      expect(municipalities, isEmpty);
      print('\n=== Invalid province code returns empty list ===');
    });

    test('municipalities are sorted alphabetically', () async {
      final municipalities = await AddressService.getMunicipalitiesByProvince(
        provinceCode: '1',
      );

      if (municipalities.length > 1) {
        for (var i = 0; i < municipalities.length - 1; i++) {
          final current = municipalities[i]['municipalityName'].toString();
          final next = municipalities[i + 1]['municipalityName'].toString();
          expect(current.compareTo(next) <= 0, true,
              reason: 'Municipalities should be sorted alphabetically');
        }
      }
    });
  });

  group('AddressService - getBarangaysByMunicipality', () {
    test('returns province regionSubCode for Aurora barangays', () async {
      final barangays = await AddressService.getBarangaysByMunicipality(
        provinceCode: '23',
        municipalityCode: '1',
      );

      expect(barangays, isNotEmpty);

      for (var barangay in barangays) {
        expect(barangay['regionSubCode'], 'III-A');
      }
    });

    test('returns barangays for Bangued (provinceCode: 1, municipalityCode: 1)',
        () async {
      final barangays = await AddressService.getBarangaysByMunicipality(
        provinceCode: '1',
        municipalityCode: '1',
      );

      expect(barangays, isNotEmpty);

      // Verify all barangays belong to the municipality
      for (var barangay in barangays) {
        expect(barangay['provinceCode'], '1');
        expect(barangay['municipalityCode'], '1');
        expect(barangay['barangayCode'], isNotNull);
        expect(barangay['barangayName'], isNotNull);
      }

      print('\n=== Barangays in Province 1, Municipality 1 (Bangued) ===');
      for (var barangay in barangays) {
        print(
            'Code: ${barangay['barangayCode']}, Name: ${barangay['barangayName']}');
      }
      print('Total barangays: ${barangays.length}');
    });

    test('returns empty list for invalid municipality code', () async {
      final barangays = await AddressService.getBarangaysByMunicipality(
        provinceCode: '1',
        municipalityCode: '9999',
      );

      expect(barangays, isEmpty);
      print('\n=== Invalid municipality code returns empty list ===');
    });

    test('returns distinct barangay names for dropdowns', () async {
      final barangays = await AddressService.getBarangaysByMunicipality(
        provinceCode: '1',
        municipalityCode: '1',
      );

      final normalizedNames = barangays
          .map(
            (barangay) =>
                barangay['barangayName'].toString().trim().toUpperCase(),
          )
          .toList();

      expect(normalizedNames.length, normalizedNames.toSet().length);
    });

    test('barangays are sorted alphabetically', () async {
      final barangays = await AddressService.getBarangaysByMunicipality(
        provinceCode: '1',
        municipalityCode: '1',
      );

      if (barangays.length > 1) {
        for (var i = 0; i < barangays.length - 1; i++) {
          final current = barangays[i]['barangayName'].toString();
          final next = barangays[i + 1]['barangayName'].toString();
          expect(current.compareTo(next) <= 0, true,
              reason: 'Barangays should be sorted alphabetically');
        }
      }
    });
  });

  group('AddressService - Complete Cascade Flow', () {
    test('complete flow: Region -> Province -> Municipality -> Barangay',
        () async {
      print('\n=== COMPLETE CASCADE FLOW TEST ===');

      // Step 1: Get provinces in Region I
      print('\nStep 1: Getting provinces in Region I...');
      final provinces = await AddressService.getProvincesByRegion(
        regionSubCode: 'I',
      );
      expect(provinces, isNotEmpty);
      print('Found ${provinces.length} provinces');

      // Step 2: Get municipalities for the first province
      final firstProvince = provinces.first;
      print(
          '\nStep 2: Getting municipalities for ${firstProvince['provinceName']} (Code: ${firstProvince['provinceCode']})...');
      final municipalities = await AddressService.getMunicipalitiesByProvince(
        provinceCode: firstProvince['provinceCode'].toString(),
      );
      expect(municipalities, isNotEmpty);
      print('Found ${municipalities.length} municipalities');

      // Step 3: Get barangays for the first municipality
      final firstMunicipality = municipalities.first;
      print(
          '\nStep 3: Getting barangays for ${firstMunicipality['municipalityName']} (Code: ${firstMunicipality['municipalityCode']})...');
      final barangays = await AddressService.getBarangaysByMunicipality(
        provinceCode: firstProvince['provinceCode'].toString(),
        municipalityCode: firstMunicipality['municipalityCode'].toString(),
      );
      expect(barangays, isNotEmpty);
      print('Found ${barangays.length} barangays');

      // Step 4: Verify complete address retrieval
      final firstBarangay = barangays.first;
      print(
          '\nStep 4: Verifying complete address for ${firstBarangay['barangayName']}...');
      final completeAddress = await AddressService.getAddress(
        provinceCode: firstProvince['provinceCode'].toString(),
        municipalityCode: firstMunicipality['municipalityCode'].toString(),
        barangayCode: firstBarangay['barangayCode'].toString(),
      );

      expect(completeAddress['barangayName'], isNotNull);
      expect(completeAddress['municipalityName'], isNotNull);
      expect(completeAddress['provinceName'], isNotNull);
      expect(completeAddress['regionCode'], isNotNull);

      print('\n✓ Complete Address:');
      print('  Barangay: ${completeAddress['barangayName']}');
      print('  Municipality: ${completeAddress['municipalityName']}');
      print('  Province: ${completeAddress['provinceName']}');
      print('  Region Code: ${completeAddress['regionCode']}');
    });

    test('complete flow for Aurora under Region III-A', () async {
      print('\n=== COMPLETE REGION III-A CASCADE FLOW TEST ===');

      print('\nStep 1: Getting provinces in Region III-A...');
      final provinces = await AddressService.getProvincesByRegion(
        regionSubCode: 'III-A',
      );
      expect(provinces, isNotEmpty);
      expect(
        provinces.map((province) => province['provinceName']),
        contains('Aurora'),
      );
      print('Found ${provinces.length} provinces in III-A');

      final aurora = provinces.firstWhere(
        (province) => province['provinceName'] == 'Aurora',
      );
      expect(aurora['regionSubCode'], 'III-A');

      print(
          '\nStep 2: Getting municipalities for ${aurora['provinceName']} (Code: ${aurora['provinceCode']})...');
      final municipalities = await AddressService.getMunicipalitiesByProvince(
        provinceCode: aurora['provinceCode'].toString(),
      );
      expect(municipalities, isNotEmpty);
      expect(
        municipalities.map((municipality) => municipality['municipalityName']),
        contains('Baler'),
      );
      print('Found ${municipalities.length} municipalities');

      final baler = municipalities.firstWhere(
        (municipality) => municipality['municipalityName'] == 'Baler',
      );
      expect(baler['regionSubCode'], 'III-A');

      print(
          '\nStep 3: Getting barangays for ${baler['municipalityName']} (Code: ${baler['municipalityCode']})...');
      final barangays = await AddressService.getBarangaysByMunicipality(
        provinceCode: aurora['provinceCode'].toString(),
        municipalityCode: baler['municipalityCode'].toString(),
      );
      expect(barangays, isNotEmpty);
      expect(
        barangays.map((barangay) => barangay['barangayName']),
        contains('BARANGAY I (POB.)'),
      );
      print('Found ${barangays.length} barangays');

      final poblacionBarangay = barangays.firstWhere(
        (barangay) => barangay['barangayName'] == 'BARANGAY I (POB.)',
      );
      expect(poblacionBarangay['regionSubCode'], 'III-A');

      print(
          '\nStep 4: Verifying complete address for ${poblacionBarangay['barangayName']}...');
      final completeAddress = await AddressService.getAddress(
        provinceCode: aurora['provinceCode'].toString(),
        municipalityCode: baler['municipalityCode'].toString(),
        barangayCode: poblacionBarangay['barangayCode'].toString(),
      );

      expect(completeAddress['provinceName'], 'Aurora');
      expect(completeAddress['municipalityName'], 'Baler');
      expect(completeAddress['barangayName'], 'BARANGAY I (POB.)');
      expect(completeAddress['regionCode'], '4');
      expect(completeAddress['regionSubCode'], 'III-A');

      print('\n✓ Complete Region III-A Address:');
      print('  Barangay: ${completeAddress['barangayName']}');
      print('  Municipality: ${completeAddress['municipalityName']}');
      print('  Province: ${completeAddress['provinceName']}');
      print('  Region Code: ${completeAddress['regionCode']}');
      print('  Region SubCode: ${completeAddress['regionSubCode']}');
    });
  });
}
