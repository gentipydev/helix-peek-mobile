import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Whether this install has been shown the guide: home opens it by itself
/// once, on the first launch, and from then on only when "How to use" asks.
///
/// Kept as a file in the app's support directory, beside the install's id,
/// and read once per run: by `main`, before the first frame, so that home
/// knows as it is drawn ([known]). Where that directory cannot be found, the
/// guide reads as shown: one that cannot be remembered would open at every
/// launch, and home offers it all the same. Where the mark cannot be written,
/// this run remembers it and the next shows the guide once more.
final class GuideSeen {
  GuideSeen({this.directory});

  /// Where the mark is kept: the app's support directory where none is given.
  final Directory? directory;
  Future<bool>? _seen;
  bool? _known;

  /// What [read] answered, or null while it has not: whether the guide has
  /// been shown, without waiting to be told.
  bool? get known => _known;

  /// Whether the guide has been shown on this install, read once per run.
  Future<bool> read() => _seen ??= _load();

  /// The guide has been shown: so for this run at once, and kept for the next.
  Future<void> mark() async {
    _known = true;
    _seen = Future<bool>.value(true);
    try {
      final File file = await _file();
      await file.parent.create(recursive: true);
      await file.writeAsString('shown');
    } on Object {
      // Nowhere to keep it: this run remembers.
    }
  }

  Future<bool> _load() async {
    bool kept;
    try {
      kept = await (await _file()).exists();
    } on Object {
      kept = true;
    }
    // Marked while this was out, it is shown whatever the file said then.
    return _known ??= kept;
  }

  Future<File> _file() async {
    final Directory base = directory ?? await getApplicationSupportDirectory();
    return File('${base.path}/guide_seen');
  }
}
