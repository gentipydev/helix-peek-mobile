import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:helixpeek/features/home/data/guide_seen.dart';

/// [GuideSeen]: not shown until it is marked, kept from then on, and never in
/// the way.

void main() {
  late Directory folder;

  setUp(() => folder = Directory.systemTemp.createTempSync('guide_seen_test'));
  tearDown(() => folder.deleteSync(recursive: true));

  test('a new install has not been shown the guide', () async {
    final GuideSeen seen = GuideSeen(directory: folder);
    expect(seen.known, isNull, reason: 'not asked yet');
    expect(await seen.read(), isFalse);
    expect(seen.known, isFalse);
    // Asking keeps nothing.
    expect(folder.listSync(), isEmpty);
  });

  test('once marked it is kept, and the next run reads it back', () async {
    final GuideSeen seen = GuideSeen(directory: folder);
    await seen.mark();
    expect(seen.known, isTrue);
    expect(await seen.read(), isTrue);
    expect(File('${folder.path}/guide_seen').existsSync(), isTrue);
    final GuideSeen next = GuideSeen(directory: folder);
    expect(await next.read(), isTrue);
    expect(next.known, isTrue);
  });

  test('it is read once a run', () async {
    final GuideSeen seen = GuideSeen(directory: folder);
    expect(await seen.read(), isFalse);
    // Marked from elsewhere since: this run has its answer already.
    await GuideSeen(directory: folder).mark();
    expect(await seen.read(), isFalse);
  });

  test('marked while its first read is still out, it reads as shown', () async {
    final GuideSeen seen = GuideSeen(directory: folder);
    final Future<bool> reading = seen.read();
    final Future<void> marking = seen.mark();
    // Known at once, before either is back.
    expect(seen.known, isTrue);
    expect(await reading, isTrue);
    await marking;
    expect(await seen.read(), isTrue);
    expect(seen.known, isTrue);
  });

  test('a support directory not made yet is made for it', () async {
    final Directory below = Directory('${folder.path}/not/yet');
    final GuideSeen seen = GuideSeen(directory: below);
    expect(await seen.read(), isFalse);
    await seen.mark();
    expect(await GuideSeen(directory: below).read(), isTrue);
  });

  test('nowhere to keep it, this run remembers and nothing throws', () async {
    final File blocked = File('${folder.path}/file')..writeAsStringSync('');
    final Directory below = Directory('${blocked.path}/below');
    final GuideSeen seen = GuideSeen(directory: below);
    expect(await seen.read(), isFalse);
    await seen.mark();
    expect(await seen.read(), isTrue);
    // The next run could not be told, and shows the guide once more.
    expect(await GuideSeen(directory: below).read(), isFalse);
  });
}
