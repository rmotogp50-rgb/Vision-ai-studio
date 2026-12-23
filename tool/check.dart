// Uji logika + FFmpeg asli: dart run tool/check.dart
import 'dart:io';

import '../lib/edit_plan.dart';

void expect(bool ok, String name) {
  stdout.writeln('${ok ? "LULUS" : "GAGAL"}  $name');
  if (!ok) exitCode = 1;
}

String run(String exe, List<String> args) {
  final r = Process.runSync(exe, args);
  if (r.exitCode != 0) throw Exception('$exe: ${r.stderr}');
  return '${r.stdout}${r.stderr}';
}

double duration(String f) => double.parse(
  run('ffprobe', [
    '-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', f, //
  ]).trim(),
);

String size(String f) => run('ffprobe', [
  '-v', 'error', '-select_streams', 'v:0', //
  '-show_entries', 'stream=width,height', '-of', 'csv=p=0', f,
]).trim();

void main() {
  final dir = Directory.systemTemp.createTempSync();
  final src = '${dir.path}/in.mp4', out = '${dir.path}/out.mp4';
  // 8 detik: nada 0-2, hening 2-5, nada 5-8.
  run('ffmpeg', [
    '-f', 'lavfi', '-i', 'testsrc=size=1280x720:rate=30:duration=8', //
    '-f', 'lavfi', '-i', 'sine=frequency=440:duration=8',
    '-af', "volume=0:enable='between(t,2,5)'",
    '-c:v', 'libx264', '-c:a', 'aac', src,
  ]);
  final keep = keepFromSilence(run('ffmpeg', silenceArgs(src)), duration(src));
  expect(keep.length == 2, 'deteksi jeda menghasilkan 2 segmen');

  for (final ratio in ['asli', '9:16', '16:9', '1:1']) {
    final o = ExportOptions(ratio: ratio, cleanAudio: true, enhanceColor: true);
    run('ffmpeg', exportArgs(src, out, keep, o, true));
    final d = duration(out);
    expect(
      d > 5 && d < 5.6,
      'ekspor $ratio: ${size(out)}, ${d.toStringAsFixed(2)} dtk',
    );
  }
  final song = '${dir.path}/music.m4a';
  run('ffmpeg', ['-f', 'lavfi', '-i', 'sine=frequency=220:duration=2', song]);
  for (final f in filters.keys) {
    final o = ExportOptions(filter: f, fade: true, cleanAudio: true);
    run('ffmpeg', exportArgs(src, out, keep, o, true, music: song));
    final d = duration(out);
    expect(d > 5 && d < 5.6, 'filter $f + fade + musik');
  }
  final silent = '${dir.path}/silent.mp4';
  run('ffmpeg', ['-i', src, '-an', '-c:v', 'copy', silent]);
  run(
    'ffmpeg',
    exportArgs(silent, out, keep, ExportOptions(), false, music: song),
  );
  expect(duration(out) < 5.6, 'musik pada video tanpa suara');

  final png = '${dir.path}/c.png';
  run('ffmpeg', [
    '-f', 'lavfi', '-i', 'color=c=red:s=400x60', '-frames:v', '1', png, //
  ]);
  for (final m in [null, song]) {
    run(
      'ffmpeg',
      exportArgs(
        src,
        out,
        keep,
        ExportOptions(),
        true,
        music: m,
        captions: [Caption(png, 0, 2), Caption(png, 3, 5)],
      ),
    );
    expect(duration(out) < 5.6, 'subtitle ${m == null ? "" : "+ musik"}');
  }
  expect(
    splitAt(const [Segment(0, 4, 'hai')], 2).first.text == 'hai',
    'teks ikut saat split',
  );

  // Video tanpa suara.
  final mute = '${dir.path}/mute.mp4';
  run('ffmpeg', ['-i', src, '-an', '-c:v', 'copy', mute]);
  run('ffmpeg', exportArgs(mute, out, keep, ExportOptions(), false));
  expect(duration(out) > 5, 'ekspor video tanpa suara');

  expect(splitAt(const [Segment(0, 4)], 2).length == 2, 'split');
  expect(keepFromSilence('', 10).single.end == 10, 'tanpa jeda tetap utuh');
  expect(keepFromSilence('silence_start: 0', 10).isEmpty, 'video hening penuh');
  dir.deleteSync(recursive: true);
}
