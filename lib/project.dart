import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'edit_plan.dart';

class Project {
  final Directory dir;
  String name;
  List<Segment> segments;
  ExportOptions options;
  Project(this.dir, this.name, this.segments, this.options);

  String get video => '${dir.path}/source.mp4';
  File get music => File('${dir.path}/music');
  File get _file => File('${dir.path}/project.json');

  Future<void> _last = Future.value();

  // Penyimpanan diantrekan agar tidak saling menimpa.
  Future<void> save() =>
      _last = _last.catchError((Object _) {}).then((_) => _write());

  Future<void> _write() async {
    final tmp = File('${_file.path}.tmp');
    await tmp.writeAsString(
      jsonEncode({
        'format': 1,
        'name': name,
        'segments': [for (final s in segments) s.toJson()],
        'options': options.toJson(),
      }),
    );
    await tmp.rename(_file.path); // tidak merusak file lama bila gagal
  }

  static Future<Directory> root() async =>
      Directory('${(await getApplicationDocumentsDirectory()).path}/projects')
          .create(recursive: true);

  static Future<Project> load(Directory d) async {
    final j = jsonDecode(
      await File('${d.path}/project.json').readAsString(),
    ) as Map<String, dynamic>;
    return Project(d, j['name'] as String, [
      for (final s in j['segments'] as List)
        Segment.fromJson(s as Map<String, dynamic>),
    ], ExportOptions.fromJson(j['options'] as Map<String, dynamic>));
  }

  static Future<List<Project>> all() async {
    final out = <Project>[];
    await for (final e in (await root()).list()) {
      if (e is! Directory) continue;
      try {
        out.add(await load(e));
      } catch (_) {
        // Lewati proyek rusak.
      }
    }
    out.sort((a, b) => b.dir.path.compareTo(a.dir.path));
    return out;
  }
}
