import 'package:flutter_test/flutter_test.dart';
import 'package:ph_address_pcic/ph_address_pcic.dart';

/// Strict dropdown cascade driven only by the stored codes:
/// provinces by RegionNo, municipalities by RegionNo + provinceCode and
/// barangays by RegionNo + provinceCode + municipalityCode. No cross-region
/// fallback, no corrections.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<List<String>> barangayNames(
    String regionNo,
    String provinceCode,
    String municipalityCode,
  ) async {
    final rows = await PcicAddressService.getBarangays(
      regionNo: regionNo,
      provinceCode: provinceCode,
      municipalityCode: municipalityCode,
    );
    return rows.map((row) => row['barangayName'].toString()).toList();
  }

  group('PcicAddressService strict cascade', () {
    test('Region 1 > ABRA > BANGUED > AGTANGAO, KIWAS, BAÑACAO', () async {
      final provinces = await PcicAddressService.getProvinces(regionNo: '1');
      final abra = provinces.firstWhere((p) => p['provinceCode'] == '1');
      expect(abra['provinceName'], 'ABRA');

      final municipalities = await PcicAddressService.getMunicipalities(
        regionNo: '1',
        provinceCode: '1',
      );
      final bangued =
          municipalities.firstWhere((m) => m['municipalityCode'] == '1');
      expect(bangued['municipalityName'], 'BANGUED');

      final names = await barangayNames('1', '1', '1');
      expect(names.take(3).toList(), ['AGTANGAO', 'KIWAS', 'BAÑACAO']);
      expect(names, hasLength(40));
      // Names are shown exactly as stored: a real Ñ, no mojibake.
      expect(names.join(), isNot(contains('Ã')));
      expect(names.join(), isNot(contains('¥')));
    });

    test('Region 13 shows its own barangays for the same codes', () async {
      final names = await barangayNames('13', '1', '1');

      expect(names, hasLength(32));
      expect(names.take(3).toList(), ['AGTANGAO', 'ANGAD', 'BAÑACAO']);
      expect(names, isNot(contains('KIWAS')));
    });

    test('provinces: every row belongs to the farmer region', () async {
      for (var region = 1; region <= 13; region++) {
        final provinces = await PcicAddressService.getProvinces(
          regionNo: '$region',
        );
        expect(provinces, isNotEmpty, reason: 'region $region');
        for (final province in provinces) {
          expect(province['regionNo'], '$region');
        }
      }
    });

    test('provinceCode 88 means a different place in each region', () async {
      final expectedNames = {
        '4': 'MANILA',
        '9': 'Isabela City',
        '12': 'NCR SECOND DISTRICT',
        '13': 'NCR',
      };
      final expectedMunicipalityCounts = {
        '4': 23,
        '9': 1,
        '12': 1,
        '13': 11,
      };

      for (final entry in expectedNames.entries) {
        final provinces =
            await PcicAddressService.getProvinces(regionNo: entry.key);
        expect(
          provinces
              .where((p) => p['provinceCode'] == '88')
              .map((p) => p['provinceName']),
          [entry.value],
          reason: 'region ${entry.key}',
        );

        final municipalities = await PcicAddressService.getMunicipalities(
          regionNo: entry.key,
          provinceCode: '88',
        );
        expect(
            municipalities, hasLength(expectedMunicipalityCounts[entry.key]!));
        for (final municipality in municipalities) {
          expect(municipality['regionNo'], entry.key);
          expect(municipality['provinceCode'], '88');
        }
      }
    });

    test('municipalities of provinceCode 88 in other regions do not leak',
        () async {
      // Regions 3 and 6 have a province 88 row but no municipality rows for it,
      // while regions 4 and 13 do. The lists must stay empty.
      for (final region in ['3', '6']) {
        final municipalities = await PcicAddressService.getMunicipalities(
          regionNo: region,
          provinceCode: '88',
        );
        expect(municipalities, isEmpty, reason: 'region $region');
      }

      // Region 4 / MANILA / QUEZON has 57 barangays; region 3 has none for the
      // same codes.
      expect(await barangayNames('4', '88', '12'), hasLength(57));
      expect(await barangayNames('3', '88', '12'), isEmpty);
    });

    test('barangays never borrow rows from other regional copies', () async {
      // Region 1 has the municipality STO. NIÑO (province 11, municipality 21)
      // but no barangay rows of its own; other regions have 32. Strict means
      // an empty list, not the other regions' rows.
      final municipalities = await PcicAddressService.getMunicipalities(
        regionNo: '1',
        provinceCode: '11',
      );
      expect(
        municipalities
            .where((m) => m['municipalityCode'] == '21')
            .map((m) => m['municipalityName']),
        ['STO. NIÑO'],
      );
      expect(await barangayNames('1', '11', '21'), isEmpty);
    });

    test('every level only returns rows matching all parent codes', () async {
      for (final region in ['1', '4', '9', '13']) {
        final provinces =
            await PcicAddressService.getProvinces(regionNo: region);
        for (final province in provinces.take(8)) {
          final provinceCode = province['provinceCode'] as String;
          final municipalities = await PcicAddressService.getMunicipalities(
            regionNo: region,
            provinceCode: provinceCode,
          );
          for (final municipality in municipalities.take(5)) {
            final municipalityCode = municipality['municipalityCode'] as String;
            final barangays = await PcicAddressService.getBarangays(
              regionNo: region,
              provinceCode: provinceCode,
              municipalityCode: municipalityCode,
            );

            // Independent count straight from the raw shard rows.
            await AddressData.loadBarangayShard(provinceCode);
            final expected = AddressData.barangayShardRecords(provinceCode)
                .where((r) =>
                    r['RegionNo'].toString() == region &&
                    r['provinceCode'].toString() == provinceCode &&
                    r['municipalityCode'].toString() == municipalityCode)
                .length;
            expect(barangays, hasLength(expected),
                reason: '$region/$provinceCode/$municipalityCode');
            for (final barangay in barangays) {
              expect(barangay['regionNo'], region);
              expect(barangay['provinceCode'], provinceCode);
              expect(barangay['municipalityCode'], municipalityCode);
            }
          }
        }
      }
    });

    test('unknown selections return empty lists', () async {
      expect(await PcicAddressService.getProvinces(regionNo: '99'), isEmpty);
      expect(
        await PcicAddressService.getMunicipalities(
          regionNo: '1',
          provinceCode: '99999',
        ),
        isEmpty,
      );
      expect(await barangayNames('1', '1', '99999'), isEmpty);
    });

    test('changing the selection only depends on the codes passed in',
        () async {
      // The services are stateless: a new province always yields a fresh
      // municipality list and a new municipality a fresh barangay list.
      final abra = await PcicAddressService.getMunicipalities(
        regionNo: '1',
        provinceCode: '1',
      );
      final batanes = await PcicAddressService.getMunicipalities(
        regionNo: '1',
        provinceCode: '10',
      );
      expect(
        abra.map((m) => m['municipalityName']),
        isNot(contains(batanes.first['municipalityName'])),
      );
      expect(
        batanes.every((m) => m['provinceCode'] == '10'),
        isTrue,
      );
      expect(await barangayNames('1', '1', '2'), isNot(contains('AGTANGAO')));
    });

    test('full address resolves strictly inside the region', () async {
      final address = await PcicAddressService.getAddress(
        regionNo: '1',
        provinceCode: '1',
        municipalityCode: '1',
        barangayCode: '2',
      );
      expect(address['barangayName'], 'KIWAS');
      expect(address['municipalityName'], 'BANGUED');
      expect(address['provinceName'], 'ABRA');

      final other = await PcicAddressService.getAddress(
        regionNo: '13',
        provinceCode: '1',
        municipalityCode: '1',
        barangayCode: '2',
      );
      expect(other['barangayName'], isNot('KIWAS'));

      final missing = await PcicAddressService.getAddress(
        regionNo: '1',
        provinceCode: '11',
        municipalityCode: '21',
        barangayCode: '1',
      );
      expect(missing['barangayName'], isNull);
    });
  });

  group('AddressService strict cascade (regionNo passed)', () {
    test('Region 1 > ABRA > BANGUED > AGTANGAO, KIWAS, BAÑACAO', () async {
      final provinces =
          await AddressService.getProvincesByRegionNo(regionNo: '1');
      expect(
        provinces.firstWhere((p) => p['provinceCode'] == '1')['provinceName'],
        'ABRA',
      );

      final municipalities = await AddressService.getMunicipalitiesByProvince(
        provinceCode: '1',
        regionNo: '1',
      );
      expect(municipalities.first['municipalityName'], 'BANGUED');

      final barangays = await AddressService.getBarangaysByMunicipality(
        provinceCode: '1',
        municipalityCode: '1',
        regionNo: '1',
      );
      expect(
        barangays.take(3).map((b) => b['barangayName']).toList(),
        ['AGTANGAO', 'KIWAS', 'BAÑACAO'],
      );
      expect(barangays, hasLength(40));
    });

    test('provinceCode 88 does not mix regions', () async {
      final r4 = await AddressService.getMunicipalitiesByProvince(
        provinceCode: '88',
        regionNo: '4',
      );
      final r3 = await AddressService.getMunicipalitiesByProvince(
        provinceCode: '88',
        regionNo: '3',
      );
      final r13 = await AddressService.getMunicipalitiesByProvince(
        provinceCode: '88',
        regionNo: '13',
      );

      expect(r4, hasLength(23));
      expect(r3, isEmpty);
      expect(r13, hasLength(11));
      expect(r4.every((m) => m['regionNo'] == '4'), isTrue);
      expect(r13.every((m) => m['regionNo'] == '13'), isTrue);
    });

    test('barangays never borrow rows from other regional copies', () async {
      expect(
        await AddressService.getBarangaysByMunicipality(
          provinceCode: '11',
          municipalityCode: '21',
          regionNo: '1',
        ),
        isEmpty,
      );
      expect(
        await AddressService.getBarangaysByMunicipality(
          provinceCode: '88',
          municipalityCode: '12',
          regionNo: '3',
        ),
        isEmpty,
      );
    });

    test('getAddress with regionNo is strict', () async {
      final address = await AddressService.getAddress(
        provinceCode: '1',
        municipalityCode: '1',
        barangayCode: '2',
        regionNo: '1',
      );
      expect(address['barangayName'], 'KIWAS');
      expect(address['regionNo'], '1');

      final missing = await AddressService.getAddress(
        provinceCode: '11',
        municipalityCode: '21',
        barangayCode: '1',
        regionNo: '1',
      );
      expect(missing['barangayName'], isNull);
    });
  });
}
