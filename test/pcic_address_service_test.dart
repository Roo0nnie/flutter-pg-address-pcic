// ignore_for_file: avoid_print

import 'package:flutter_test/flutter_test.dart';
import 'package:ph_address_pcic/ph_address_pcic.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PcicAddressService', () {
    test('returns the available region numbers', () async {
      final regionNumbers = await PcicAddressService.getRegionNumbers();

      expect(regionNumbers, isNotEmpty);
      expect(regionNumbers.first['regionNo'], '1');
      expect(regionNumbers.first['regionOptions'], containsAll(['1', '3A']));
      expect(
        regionNumbers.map((region) => region['regionNo']),
        containsAll(['1', '2']),
      );
    });

    test('returns region options for a region number including 3A', () async {
      final regionOptions = await PcicAddressService.getRegionOptions(
        regionNo: '1',
      );

      expect(regionOptions, isNotEmpty);
      expect(
        regionOptions.map((regionOption) => regionOption['regionOption']),
        containsAll(['1', '3A']),
      );

      final specialOption = regionOptions.firstWhere(
        (regionOption) => regionOption['regionOption'] == '3A',
      );
      expect(specialOption['regionNo'], '1');
      expect(specialOption['isSpecialRegion'], true);
    });

    test('returns provinces by PCIC region number', () async {
      final provinces = await PcicAddressService.getProvinces(regionNo: '1');

      expect(provinces, isNotEmpty);
      expect(
        provinces.map((province) => province['provinceName']),
        containsAll(['ABRA', 'Batanes']),
      );
      // Strict: only rows stored for RegionNo 1 are listed.
      expect(
        provinces.map((province) => province['provinceName']),
        isNot(contains('METRO MANILA')),
      );

      for (final province in provinces) {
        expect(province['regionNo'], '1');
      }
    });

    test('returns only 3A provinces when the 3A option is selected', () async {
      final provinces = await PcicAddressService.getProvinces(
        regionNo: '1',
        regionOption: '3A',
      );

      print('\n=== Provinces for PCIC Region 1 with 3A option ===');
      for (final province in provinces) {
        print(
          'Province ID: ${province['provinceId']}, '
          'Code: ${province['provinceCode']}, '
          'Name: ${province['provinceName']}, '
          'Region SubCode: ${province['regionSubCode']}',
        );
      }

      expect(provinces, isNotEmpty);
      expect(
        provinces.map((province) => province['provinceName']),
        containsAll(['Aurora', 'Nueva Ecija']),
      );
      expect(
        provinces.map((province) => province['provinceName']),
        isNot(contains('Bataan')),
      );

      for (final province in provinces) {
        expect(province['regionNo'], '1');
        expect(province['regionOption'], '3A');
        expect(province['regionSubCode'], '3A');
      }
    });

    test('lists exactly the province rows stored for the region', () async {
      final provinces = await PcicAddressService.getProvinces(regionNo: '1');
      final provinceCodeOneEntries = provinces
          .where((province) => province['provinceCode'] == '1')
          .toList();

      expect(provinceCodeOneEntries, hasLength(1));
      expect(provinceCodeOneEntries.single['provinceName'], 'ABRA');
      expect(provinceCodeOneEntries.single['provinceId'], isNotNull);

      final codes = provinces.map((province) => province['provinceCode']);
      expect(codes.toSet(), hasLength(provinces.length));
    });

    test('returns municipalities by PCIC region number and province code',
        () async {
      final municipalities = await PcicAddressService.getMunicipalities(
        regionNo: '1',
        provinceCode: '1',
      );

      expect(municipalities, isNotEmpty);
      expect(
        municipalities.map((municipality) => municipality['municipalityName']),
        contains('BANGUED'),
      );

      for (final municipality in municipalities) {
        expect(municipality['regionNo'], '1');
        expect(municipality['provinceCode'], '1');
      }
    });

    test('returns normalized 3A region for Aurora municipalities', () async {
      final municipalities = await PcicAddressService.getMunicipalities(
        regionNo: '1',
        provinceCode: '23',
      );

      expect(municipalities, isNotEmpty);
      expect(
        municipalities.map((municipality) => municipality['municipalityName']),
        contains('Baler'),
      );

      for (final municipality in municipalities) {
        expect(municipality['regionNo'], '1');
        expect(municipality['provinceCode'], '23');
        expect(municipality['regionSubCode'], '3A');
      }
    });

    test('returns barangays for a municipality selected from PCIC results',
        () async {
      final provinces = await PcicAddressService.getProvinces(regionNo: '1');
      final abra = provinces.firstWhere(
        (province) => province['provinceName'] == 'ABRA',
      );

      final municipalities = await PcicAddressService.getMunicipalities(
        regionNo: '1',
        provinceCode: '1',
        provinceId: abra['provinceId'].toString(),
      );

      final bangued = municipalities.firstWhere(
        (municipality) => municipality['municipalityName'] == 'BANGUED',
      );

      final barangays = await PcicAddressService.getBarangays(
        regionNo: '1',
        provinceCode: '1',
        municipalityCode: bangued['municipalityCode'].toString(),
        provinceId: abra['provinceId'].toString(),
        municipalityId: bangued['municipalityId'].toString(),
      );

      expect(barangays, isNotEmpty);
      expect(
        barangays.map((barangay) => barangay['barangayName']),
        contains('AGTANGAO'),
      );
      expect(
        barangays.map((barangay) => barangay['barangayName']),
        isNot(contains('DILIMAN')),
      );

      for (final barangay in barangays) {
        expect(barangay['regionNo'], '1');
        expect(barangay['provinceCode'], '1');
        expect(
          barangay['municipalityCode'],
          bangued['municipalityCode'].toString(),
        );
        expect(barangay['municipalityName'], 'BANGUED');
      }
    });

    test('provinceId and municipalityId must belong to the selected codes',
        () async {
      final provinces = await PcicAddressService.getProvinces(regionNo: '1');
      final abra = provinces.firstWhere(
        (province) => province['provinceName'] == 'ABRA',
      );
      final municipalities = await PcicAddressService.getMunicipalities(
        regionNo: '1',
        provinceCode: '1',
        provinceId: abra['provinceId'].toString(),
      );
      final bangued = municipalities.firstWhere(
        (municipality) => municipality['municipalityName'] == 'BANGUED',
      );
      final boliney = municipalities.firstWhere(
        (municipality) => municipality['municipalityName'] == 'BOLINEY',
      );

      final matching = await PcicAddressService.getBarangays(
        regionNo: '1',
        provinceCode: '1',
        municipalityCode: bangued['municipalityCode'].toString(),
        provinceId: abra['provinceId'].toString(),
        municipalityId: bangued['municipalityId'].toString(),
      );
      expect(matching, hasLength(40));

      // The municipality id of BOLINEY does not belong to BANGUED's code.
      final mismatched = await PcicAddressService.getBarangays(
        regionNo: '1',
        provinceCode: '1',
        municipalityCode: bangued['municipalityCode'].toString(),
        provinceId: abra['provinceId'].toString(),
        municipalityId: boliney['municipalityId'].toString(),
      );
      expect(mismatched, isEmpty);

      // A province id that is not ABRA's does not match province code 1.
      final wrongProvince = await PcicAddressService.getMunicipalities(
        regionNo: '1',
        provinceCode: '1',
        provinceId: '999999',
      );
      expect(wrongProvince, isEmpty);
    });

    test(
        'returns Aurora barangays for a 3A municipality selected from PCIC results',
        () async {
      final provinces = await PcicAddressService.getProvinces(
        regionNo: '1',
        regionOption: '3A',
      );
      final aurora = provinces.firstWhere(
        (province) => province['provinceName'] == 'Aurora',
      );

      final municipalities = await PcicAddressService.getMunicipalities(
        regionNo: '1',
        provinceCode: '23',
        provinceId: aurora['provinceId'].toString(),
      );

      final baler = municipalities.firstWhere(
        (municipality) => municipality['municipalityName'] == 'Baler',
      );

      final barangays = await PcicAddressService.getBarangays(
        regionNo: '1',
        provinceCode: '23',
        municipalityCode: baler['municipalityCode'].toString(),
        provinceId: aurora['provinceId'].toString(),
        municipalityId: baler['municipalityId'].toString(),
      );

      expect(barangays, isNotEmpty);
      expect(
        barangays.map((barangay) => barangay['barangayName']),
        contains('BARANGAY I (POB.)'),
      );

      for (final barangay in barangays) {
        expect(barangay['regionNo'], '1');
        expect(barangay['provinceCode'], '23');
        expect(
          barangay['municipalityCode'],
          baler['municipalityCode'].toString(),
        );
        expect(barangay['municipalityName'], 'Baler');
        expect(barangay['regionSubCode'], '3A');
      }
    });

    test('returns barangays by full PCIC cascade', () async {
      final barangays = await PcicAddressService.getBarangays(
        regionNo: '1',
        provinceCode: '1',
        municipalityCode: '1',
      );

      expect(barangays, isNotEmpty);
      expect(
        barangays.map((barangay) => barangay['barangayName']),
        contains('AGTANGAO'),
      );

      for (final barangay in barangays) {
        expect(barangay['regionNo'], '1');
        expect(barangay['provinceCode'], '1');
        expect(barangay['municipalityCode'], '1');
      }
    });

    test('returns normalized 3A region for Aurora barangays', () async {
      final barangays = await PcicAddressService.getBarangays(
        regionNo: '1',
        provinceCode: '23',
        municipalityCode: '1',
      );

      expect(barangays, isNotEmpty);
      expect(
        barangays.map((barangay) => barangay['barangayName']),
        contains('BARANGAY I (POB.)'),
      );

      for (final barangay in barangays) {
        expect(barangay['regionNo'], '1');
        expect(barangay['provinceCode'], '23');
        expect(barangay['municipalityCode'], '1');
        expect(barangay['regionSubCode'], '3A');
      }
    });

    test(
        'cascades selected province and municipality results even when dataset region values drift',
        () async {
      final provinces = await PcicAddressService.getProvinces(regionNo: '5');
      final albay = provinces.firstWhere(
        (province) => province['provinceName'] == 'Albay',
      );

      final municipalities = await PcicAddressService.getMunicipalities(
        regionNo: '5',
        provinceCode: albay['provinceCode'].toString(),
        provinceId: albay['provinceId'].toString(),
      );

      expect(municipalities, isNotEmpty);
      expect(
        municipalities.map((municipality) => municipality['municipalityName']),
        contains('BACACAY'),
      );

      final bacacay = municipalities.firstWhere(
        (municipality) => municipality['municipalityName'] == 'BACACAY',
      );

      final barangays = await PcicAddressService.getBarangays(
        regionNo: '5',
        provinceCode: albay['provinceCode'].toString(),
        municipalityCode: bacacay['municipalityCode'].toString(),
        provinceId: albay['provinceId'].toString(),
        municipalityId: bacacay['municipalityId'].toString(),
      );

      expect(barangays, isNotEmpty);
      expect(
        barangays.map((barangay) => barangay['barangayName']),
        contains('BACLAYON'),
      );
      expect(
        barangays.where((barangay) => barangay['barangayName'] == 'BACLAYON'),
        hasLength(1),
      );

      final address = await PcicAddressService.getAddress(
        regionNo: '5',
        provinceCode: albay['provinceCode'].toString(),
        municipalityCode: bacacay['municipalityCode'].toString(),
        barangayCode: '1',
      );

      expect(address['regionNo'], '5');
      expect(address['provinceCode'], '35');
      expect(address['provinceName'], 'Albay');
      expect(address['municipalityCode'], '1');
      expect(address['municipalityName'], 'BACACAY');
      expect(address['barangayCode'], '1');
      expect(address['barangayName'], 'BACLAYON');
      expect(address['regionCode'], '6');
      expect(address['regionSubCode'], 'V');
    });

    test(
        'returns the resolved address for region 3 province 21 municipality 4 barangay 40',
        () async {
      final provinces = await PcicAddressService.getProvinces(regionNo: '3');
      final tarlac = provinces.firstWhere(
        (province) => province['provinceCode'] == '21',
      );

      expect(tarlac['provinceName'], 'Tarlac');

      final municipalities = await PcicAddressService.getMunicipalities(
        regionNo: '3',
        provinceCode: '21',
        provinceId: tarlac['provinceId'].toString(),
      );
      final moncada = municipalities.firstWhere(
        (municipality) => municipality['municipalityCode'] == '4',
      );

      expect(moncada['municipalityName'], 'MONCADA');

      final barangays = await PcicAddressService.getBarangays(
        regionNo: '3',
        provinceCode: '21',
        municipalityCode: '4',
        provinceId: tarlac['provinceId'].toString(),
        municipalityId: moncada['municipalityId'].toString(),
      );

      expect(barangays, isNotEmpty);
      expect(
        barangays.map((barangay) => barangay['barangayName']),
        contains('ABLANG-SAPANG'),
      );
      expect(
        barangays.map((barangay) => barangay['barangayName']),
        contains('LAPSING'),
      );

      final address = await PcicAddressService.getAddress(
        regionNo: '3',
        provinceCode: '21',
        municipalityCode: '4',
        barangayCode: '40',
      );

      expect(address['regionNo'], '3');
      expect(address['regionCode'], isNull);
      expect(address['regionSubCode'], 'III');
      expect(address['provinceCode'], '21');
      expect(address['provinceName'], 'Tarlac');
      expect(address['municipalityCode'], '4');
      expect(address['municipalityName'], 'MONCADA');
      expect(address['barangayCode'], '40');
      expect(address['barangayName'], 'LAPSING');
    });

    test('includes barangay 40 for region 3 province 21 municipality 4',
        () async {
      final barangays = await PcicAddressService.getBarangays(
        regionNo: '3',
        provinceCode: '21',
        municipalityCode: '4',
      );

      final barangay40 = barangays.cast<Map<String, dynamic>?>().firstWhere(
            (barangay) => barangay?['barangayCode']?.toString() == '40',
            orElse: () => null,
          );

      print('\n=== Region 3 / Province 21 / Municipality 4 / Barangay 40 ===');
      if (barangay40 == null) {
        print('Barangay 40: NONE');
      } else {
        print(
          'Barangay 40: ${barangay40['barangayName']} '
          '(Region ${barangay40['regionNo']}, '
          'Province ${barangay40['provinceCode']}, '
          'Municipality ${barangay40['municipalityCode']})',
        );
      }

      expect(barangays, isNotEmpty);
      expect(barangay40, isNotNull);
      expect(barangay40?['barangayName'], 'LAPSING');
    });

    test('returns the complete PCIC address by full code set', () async {
      final address = await PcicAddressService.getAddress(
        regionNo: '1',
        provinceCode: '1',
        municipalityCode: '1',
        barangayCode: '1',
      );

      print('\n=== Complete PCIC Address Fetch ===');
      print('Region No: ${address['regionNo']}');
      print('Province Code: ${address['provinceCode']}');
      print('Municipality Code: ${address['municipalityCode']}');
      print('Barangay Code: ${address['barangayCode']}');
      print('Province Name: ${address['provinceName']}');
      print('Municipality Name: ${address['municipalityName']}');
      print('Barangay Name: ${address['barangayName']}');
      print('Region Code: ${address['regionCode']}');
      print('Region SubCode: ${address['regionSubCode']}');

      expect(address['regionNo'], '1');
      expect(address['provinceCode'], '1');
      expect(address['provinceName'], 'ABRA');
      expect(address['municipalityCode'], '1');
      expect(address['municipalityName'], 'BANGUED');
      expect(address['barangayCode'], '1');
      expect(address['barangayName'], 'AGTANGAO');
      expect(address['regionCode'], '1');
      expect(address['regionSubCode'], 'I');
    });

    test('returns the complete 3A PCIC address by full code set', () async {
      final address = await PcicAddressService.getAddress(
        regionNo: '1',
        provinceCode: '23',
        municipalityCode: '1',
        barangayCode: '1',
      );

      expect(address['regionNo'], '1');
      expect(address['provinceCode'], '23');
      expect(address['provinceName'], 'Aurora');
      expect(address['municipalityCode'], '1');
      expect(address['municipalityName'], 'Baler');
      expect(address['barangayCode'], '1');
      expect(address['barangayName'], 'BARANGAY I (POB.)');
      expect(address['regionCode'], '4');
      expect(address['regionSubCode'], '3A');
    });
  });
}
