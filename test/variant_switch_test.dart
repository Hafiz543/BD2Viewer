import 'package:bd2_viewer/models/mod_entry.dart';
import 'package:bd2_viewer/services/variant_switch.dart';
import 'package:flutter_test/flutter_test.dart';

ModEntry _mod(String name) => ModEntry(
      name: name,
      folderPath: '/tmp/$name',
      skeletonPath: '/tmp/$name/$name.skel',
      totalBytes: 1,
    );

void main() {
  late List<PreviewVariant> variants;

  setUp(() {
    variants = [
      PreviewVariant(label: 'Utama', entry: _mod('utama')),
      PreviewVariant(label: 'Cutscene', entry: _mod('cutscene')),
      PreviewVariant(label: 'Dating'),
    ];
  });

  test('label aktif awal dan hasMultiple benar', () {
    final c = VariantSwitchController(
      variants: variants,
      activeLabel: 'Utama',
    );
    expect(c.activeLabel, 'Utama');
    expect(c.labels, ['Utama', 'Cutscene', 'Dating']);
    expect(c.hasMultiple, isTrue);
    expect(c.activeEntry?.name, 'utama');
  });

  test('satu varian saja: hasMultiple false', () {
    final c = VariantSwitchController(
      variants: [PreviewVariant(label: 'Utama', entry: _mod('utama'))],
      activeLabel: 'Utama',
    );
    expect(c.hasMultiple, isFalse);
  });

  test('pindah ke varian tersimpan tidak memanggil resolver', () async {
    final c = VariantSwitchController(
      variants: variants,
      activeLabel: 'Utama',
    );
    var resolverCalled = false;
    final entry = await c.select('Cutscene', (_) async {
      resolverCalled = true;
      return null;
    });

    expect(entry?.name, 'cutscene');
    expect(c.activeLabel, 'Cutscene');
    expect(resolverCalled, isFalse);
  });

  test('pindah ke varian belum tersimpan memanggil resolver', () async {
    final c = VariantSwitchController(
      variants: variants,
      activeLabel: 'Utama',
    );
    final entry = await c.select(
      'Dating',
      (_) async => _mod('dating'),
    );

    expect(entry?.name, 'dating');
    expect(c.activeLabel, 'Dating');
  });

  test('resolver gagal: varian aktif tidak berubah', () async {
    final c = VariantSwitchController(
      variants: variants,
      activeLabel: 'Utama',
    );
    final entry = await c.select('Dating', (_) async => null);

    expect(entry, isNull);
    expect(c.activeLabel, 'Utama');
  });

  test('varian tidak dikenal: null dan aktif tidak berubah', () async {
    final c = VariantSwitchController(
      variants: variants,
      activeLabel: 'Utama',
    );
    final entry = await c.select('TidakAda', (_) async => _mod('x'));

    expect(entry, isNull);
    expect(c.activeLabel, 'Utama');
  });

  test('memilih varian yang sudah aktif tidak memanggil resolver',
      () async {
    final c = VariantSwitchController(
      variants: variants,
      activeLabel: 'Utama',
    );
    var resolverCalled = false;
    final entry = await c.select('Utama', (_) async {
      resolverCalled = true;
      return null;
    });

    expect(entry?.name, 'utama');
    expect(resolverCalled, isFalse);
  });

  test('updateEntry menyimpan entry varian untuk pemakaian berikut',
      () async {
    final c = VariantSwitchController(
      variants: variants,
      activeLabel: 'Utama',
    );
    c.updateEntry('Dating', _mod('dating'));
    var resolverCalled = false;
    final entry = await c.select('Dating', (_) async {
      resolverCalled = true;
      return null;
    });

    expect(entry?.name, 'dating');
    expect(resolverCalled, isFalse);
  });
}
