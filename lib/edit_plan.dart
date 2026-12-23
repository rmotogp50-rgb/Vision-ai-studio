// Logika editing murni (tanpa Flutter) agar bisa diuji terpisah.

class Segment {
  final double start, end;
  final String text; // subtitle, boleh kosong
  const Segment(this.start, this.end, [this.text = '']);
  double get length => end - start;
  Segment withText(String t) => Segment(start, end, t);
  Map<String, dynamic> toJson() => {'s': start, 'e': end, 't': text};
  factory Segment.fromJson(Map<String, dynamic> j) => Segment(
    (j['s'] as num).toDouble(),
    (j['e'] as num).toDouble(),
    j['t'] as String? ?? '',
  );
}

/// Gambar subtitle beserta waktu tampilnya di video hasil.
class Caption {
  final String png;
  final double start, end;
  const Caption(this.png, this.start, this.end);
}

/// Ubah log `silencedetect` menjadi bagian yang dipertahankan.
List<Segment> keepFromSilence(
  String log,
  double duration, {
  double pad = 0.12,
  double minKeep = 0.3,
}) {
  final re = RegExp(r'silence_(start|end):\s*(-?[0-9.]+)');
  final keep = <Segment>[];
  var cursor = 0.0;
  double? silenceStart;
  void add(double a, double b) {
    a = a.clamp(0.0, duration).toDouble();
    b = b.clamp(0.0, duration).toDouble();
    if (b - a >= minKeep) keep.add(Segment(a, b));
  }

  for (final m in re.allMatches(log)) {
    final t = double.tryParse(m.group(2)!);
    if (t == null) continue;
    if (m.group(1) == 'start') {
      silenceStart = t < 0 ? 0 : t;
    } else if (silenceStart != null) {
      // Jeda pendek setelah diberi padding tidak perlu dipotong.
      if (t - silenceStart > pad * 2) {
        add(cursor, silenceStart == 0 ? 0 : silenceStart + pad);
        cursor = t - pad;
      }
      silenceStart = null;
    }
  }
  if (silenceStart != null) {
    add(cursor, silenceStart == 0 ? 0 : silenceStart + pad);
  } else {
    add(cursor, duration);
  }
  return keep;
}

/// Potong segmen yang memuat [t] menjadi dua.
List<Segment> splitAt(List<Segment> list, double t) => [
  for (final s in list)
    if (t > s.start + 0.1 && t < s.end - 0.1) ...[
      Segment(s.start, t, s.text),
      Segment(t, s.end),
    ] else
      s,
];

const filters = <String, String>{
  'Tanpa': '',
  'Hangat': 'colorbalance=rs=.08:bs=-.08:rm=.05:bm=-.05',
  'Dingin': 'colorbalance=rs=-.08:bs=.08:rm=-.04:bm=.04',
  'Sinematik':
      'eq=contrast=1.12:saturation=0.9,colorbalance=bs=.08:rh=.06:bh=-.05',
  'Vintage': 'curves=preset=vintage',
  'Hitam putih': 'hue=s=0',
};

class ExportOptions {
  String filter;
  bool fade;
  String ratio; // asli, 9:16, 16:9, 1:1
  int resolution; // sisi pendek
  bool cleanAudio, enhanceColor;
  ExportOptions({
    this.ratio = 'asli',
    this.resolution = 720,
    this.cleanAudio = false,
    this.enhanceColor = false,
    this.filter = 'Tanpa',
    this.fade = false,
  });
  Map<String, dynamic> toJson() => {
    'ratio': ratio,
    'res': resolution,
    'audio': cleanAudio,
    'color': enhanceColor,
    'filter': filter,
    'fade': fade,
  };
  factory ExportOptions.fromJson(Map<String, dynamic> j) => ExportOptions(
    ratio: j['ratio'] as String,
    resolution: j['res'] as int,
    cleanAudio: j['audio'] as bool,
    enhanceColor: j['color'] as bool,
    filter: j['filter'] as String? ?? 'Tanpa',
    fade: j['fade'] as bool? ?? false,
  );
}

List<String> silenceArgs(String input) => [
  '-hide_banner', '-nostats', '-i', input, '-vn', //
  '-af', 'silencedetect=noise=-32dB:d=0.6', '-f', 'null', '-',
];

List<String> exportArgs(
  String input,
  String output,
  List<Segment> segments,
  ExportOptions o,
  bool hasAudio, {
  String? music,
  List<Caption> captions = const [],
}) {
  if (segments.isEmpty) throw ArgumentError('Tidak ada segmen');
  final g = StringBuffer();
  final pads = StringBuffer();
  const d = 0.2;
  for (var i = 0; i < segments.length; i++) {
    final a = segments[i].start.toStringAsFixed(3);
    final b = segments[i].end.toStringAsFixed(3);
    final len = segments[i].length;
    // Fade hanya di sambungan, bukan di awal atau akhir video.
    final fadeIn = o.fade && i > 0 && len > 0.5;
    final fadeOut = o.fade && i < segments.length - 1 && len > 0.5;
    final out = (len - d).toStringAsFixed(3);
    g.write(
      '[0:v:0]trim=start=$a:end=$b,setpts=PTS-STARTPTS'
      '${fadeIn ? ",fade=t=in:st=0:d=$d" : ""}'
      '${fadeOut ? ",fade=t=out:st=$out:d=$d" : ""}[v$i];',
    );
    pads.write('[v$i]');
    if (hasAudio) {
      g.write(
        '[0:a:0]atrim=start=$a:end=$b,asetpts=PTS-STARTPTS'
        '${fadeIn ? ",afade=t=in:st=0:d=$d" : ""}'
        '${fadeOut ? ",afade=t=out:st=$out:d=$d" : ""}[a$i];',
      );
      pads.write('[a$i]');
    }
  }
  g.write('${pads}concat=n=${segments.length}:v=1:a=${hasAudio ? 1 : 0}[vc]');
  if (hasAudio) g.write('[ac]');

  final r = o.resolution;
  final video = <String>[];
  if (o.ratio == 'asli') {
    video.add("scale=w='if(gt(iw,ih),-2,$r)':h='if(gt(iw,ih),$r,-2)'");
  } else {
    final p = o.ratio.split(':').map(int.parse).toList();
    final w = p[0] >= p[1] ? (r * p[0] / p[1] / 2).round() * 2 : r;
    final h = p[0] >= p[1] ? r : (r * p[1] / p[0] / 2).round() * 2;
    video.add('scale=$w:$h:force_original_aspect_ratio=increase');
    video.add('crop=$w:$h');
  }
  if (o.enhanceColor) video.add('eq=contrast=1.06:saturation=1.12');
  final look = filters[o.filter] ?? '';
  if (look.isNotEmpty) video.add(look);
  video.addAll(['setsar=1', 'fps=30', 'format=yuv420p']);
  g.write(';[vc]${video.join(',')}[${captions.isEmpty ? "vout" : "s0"}]');
  final first = music == null ? 1 : 2; // nomor input gambar pertama
  for (var i = 0; i < captions.length; i++) {
    final c = captions[i];
    final next = i == captions.length - 1 ? 'vout' : 's${i + 1}';
    g.write(
      ';[s$i][${first + i}:v:0]overlay=x=(W-w)/2:y=H-h-H*0.08:'
      "enable='gte(t,${c.start.toStringAsFixed(3)})"
      "*lt(t,${c.end.toStringAsFixed(3)})'[$next]",
    );
  }

  if (hasAudio) {
    final audio = <String>[
      if (o.cleanAudio) ...[
        'highpass=f=80',
        'afftdn',
        'loudnorm=I=-16:TP=-1.5:LRA=11',
      ],
      'aresample=48000',
    ];
    g.write(';[ac]${audio.join(',')}[${music == null ? "aout" : "voice"}]');
  }

  if (music != null) {
    final total = segments.fold(0.0, (t, s) => t + s.length);
    g.write(
      ';[1:a:0]aresample=48000,aformat=channel_layouts=stereo,'
      'volume=0.25,atrim=duration=${total.toStringAsFixed(3)}'
      '[${hasAudio ? "music" : "aout"}]',
    );
    if (hasAudio) {
      // Musik otomatis mengecil saat ada suara bicara.
      g.write(
        ';[voice]aformat=channel_layouts=stereo,asplit=2[main][key];'
        '[music][key]sidechaincompress=threshold=0.03:ratio=8:'
        'attack=20:release=400[duck];'
        '[main][duck]amix=inputs=2:duration=first:normalize=0,'
        'alimiter=limit=0.95[aout]',
      );
    }
  }

  return [
    '-y', '-i', input, //
    if (music != null) ...['-stream_loop', '-1', '-i', music],
    for (final c in captions) ...['-i', c.png],
    '-filter_complex', g.toString(), '-map', '[vout]', //
    if (hasAudio || music != null) ...[
      '-map', '[aout]', '-c:a', 'aac', '-b:a', '160k', //
    ],
    '-c:v', 'libx264', '-preset', 'veryfast', '-crf', '21',
    '-movflags', '+faststart', output,
  ];
}
