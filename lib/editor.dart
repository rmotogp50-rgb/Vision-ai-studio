import 'dart:async';
import 'dart:io';

import 'package:ffmpeg_kit_flutter_new_min_gpl/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_min_gpl/ffprobe_kit.dart';
import 'package:ffmpeg_kit_flutter_new_min_gpl/return_code.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart' hide Caption;

import 'captions.dart';
import 'edit_plan.dart';
import 'main.dart';
import 'project.dart';

class Editor extends StatefulWidget {
  final Project project;
  const Editor({super.key, required this.project});
  @override
  State<Editor> createState() => _EditorState();
}

class _EditorState extends State<Editor> {
  late final Project p = widget.project;
  late final VideoPlayerController video = VideoPlayerController.file(
    File(p.video),
  );
  final undo = <List<Segment>>[], redo = <List<Segment>>[];
  int selected = 0;
  bool seeking = false, working = false;

  double get position => video.value.position.inMilliseconds / 1000;
  double get total => video.value.duration.inMilliseconds / 1000;

  @override
  void initState() {
    super.initState();
    video
        .initialize()
        .then((_) {
          if (mounted) setState(() {});
        })
        .catchError((Object e) {
          if (mounted) toast(context, 'Pratinjau gagal: $e');
        });
    video.addListener(skipRemoved);
  }

  @override
  void dispose() {
    video.dispose();
    super.dispose();
  }

  // Pratinjau melewati bagian yang sudah dipotong.
  Future<void> skipRemoved() async {
    if (!video.value.isPlaying || seeking) return;
    final t = position;
    if (p.segments.any((s) => t >= s.start - 0.05 && t < s.end)) return;
    seeking = true;
    final next = p.segments.where((s) => s.start > t);
    if (next.isEmpty) {
      await video.pause();
    } else {
      await seek(next.first.start);
    }
    seeking = false;
  }

  Future<void> seek(double t) =>
      video.seekTo(Duration(milliseconds: (t * 1000).round()));

  void change(List<Segment> next) {
    undo.add(p.segments);
    redo.clear();
    apply(next);
  }

  void apply(List<Segment> next) {
    setState(() {
      p.segments = next;
      selected = selected.clamp(0, next.length - 1).toInt();
    });
    p.save().catchError((Object e) {
      if (mounted) toast(context, 'Gagal menyimpan: $e');
    });
  }

  Future<void> editText() async {
    await video.pause();
    if (!mounted) return;
    final index = selected;
    var draft = p.segments[index].text;
    final text = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Subtitle potongan ${index + 1}'),
        content: TextFormField(
          initialValue: draft,
          autofocus: true,
          maxLines: 3,
          maxLength: 120,
          onChanged: (v) => draft = v,
          decoration: const InputDecoration(hintText: 'Ketik ucapan di sini'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, draft),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    if (text == null || !mounted) return;
    change([...p.segments]..[index] = p.segments[index].withText(text));
  }

  String captionAt(double t) {
    for (final s in p.segments) {
      if (t >= s.start && t < s.end) return s.text;
    }
    return '';
  }

  Future<void> autoEdit() async {
    await video.pause();
    setState(() => working = true);
    try {
      final session = await FFmpegKit.executeWithArguments(
        silenceArgs(p.video),
      );
      if (!ReturnCode.isSuccess(await session.getReturnCode())) {
        throw Exception('Audio tidak bisa dianalisis (video tanpa suara?)');
      }
      final keep = keepFromSilence(
        await session.getAllLogsAsString() ?? '',
        total,
      );
      if (keep.isEmpty) throw Exception('Seluruh video terdeteksi hening');
      p.options
        ..cleanAudio = true
        ..enhanceColor = true;
      final hadText = p.segments.any((s) => s.text.isNotEmpty);
      if (hadText) {
        throw Exception('Hapus subtitle atau Undo dulu sebelum Generate lagi');
      }
      change(keep);
      final cut = total - keep.fold(0.0, (a, s) => a + s.length);
      if (mounted) {
        toast(
          context,
          '${cut.toStringAsFixed(1)} detik jeda dibuang. Suara dan warna diperbaiki saat ekspor.',
        );
      }
    } catch (e) {
      if (mounted) toast(context, '$e');
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  Future<void> export() async {
    await video.pause();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(16),
            children: [
              const Text('Ukuran layar (potong dari tengah)'),
              Wrap(
                spacing: 8,
                children: [
                  for (final r in ['asli', '9:16', '16:9', '1:1'])
                    ChoiceChip(
                      label: Text(r),
                      selected: p.options.ratio == r,
                      onSelected: (_) => set(() => p.options.ratio = r),
                    ),
                ],
              ),
              const Text('Resolusi'),
              Wrap(
                spacing: 8,
                children: [
                  for (final r in [480, 720, 1080])
                    ChoiceChip(
                      label: Text('${r}p'),
                      selected: p.options.resolution == r,
                      onSelected: (_) => set(() => p.options.resolution = r),
                    ),
                ],
              ),
              SwitchListTile(
                title: const Text('Bersihkan noise dan ratakan suara'),
                value: p.options.cleanAudio,
                onChanged: (v) => set(() => p.options.cleanAudio = v),
              ),
              SwitchListTile(
                title: const Text('Pertajam warna'),
                value: p.options.enhanceColor,
                onChanged: (v) => set(() => p.options.enhanceColor = v),
              ),
              const Text('Filter'),
              Wrap(
                spacing: 8,
                children: [
                  for (final f in filters.keys)
                    ChoiceChip(
                      label: Text(f),
                      selected: p.options.filter == f,
                      onSelected: (_) => set(() => p.options.filter = f),
                    ),
                ],
              ),
              SwitchListTile(
                title: const Text('Transisi fade di sambungan'),
                value: p.options.fade,
                onChanged: (v) => set(() => p.options.fade = v),
              ),
              ListTile(
                leading: const Icon(Icons.music_note),
                title: Text(
                  p.music.existsSync()
                      ? 'Ganti musik latar'
                      : 'Tambah musik latar',
                ),
                onTap: () async {
                  try {
                    final f = await openFile(
                      acceptedTypeGroups: [
                        const XTypeGroup(
                          label: 'Audio',
                          mimeTypes: ['audio/*'],
                        ),
                      ],
                    );
                    if (f == null) return;
                    await f.saveTo(p.music.path);
                    set(() {});
                  } catch (e) {
                    if (mounted) toast(context, 'Gagal: $e');
                  }
                },
                trailing: p.music.existsSync()
                    ? IconButton(
                        tooltip: 'Hapus musik',
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          p.music.deleteSync();
                          set(() {});
                        },
                      )
                    : null,
              ),
              FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Ekspor MP4'),
              ),
            ],
          ),
        ),
      ),
    );
    await p.save();
    if (ok == true) await render();
  }

  Future<void> render() async {
    final progress = ValueNotifier<double>(0);
    final expected = p.segments.fold(0.0, (a, s) => a + s.length);
    var dialogOpen = false;
    String? out;
    var captions = <Caption>[];
    try {
      if (!await Gal.requestAccess(toAlbum: true)) {
        throw Exception('Izin galeri ditolak');
      }
      final probe = await FFprobeKit.getMediaInformation(p.video);
      final hasAudio =
          probe.getMediaInformation()?.getStreams().any(
            (s) => s.getType() == 'audio',
          ) ??
          false;
      out =
          '${(await getTemporaryDirectory()).path}/vision_${DateTime.now().millisecondsSinceEpoch}.mp4';
      captions = await renderCaptions(
        p.segments,
        p.options.resolution,
        (await getTemporaryDirectory()).path,
      );
      if (!mounted) return;
      dialogOpen = true;
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (c) => PopScope(
          canPop: false,
          child: AlertDialog(
            title: const Text('Merender, jangan tutup aplikasi'),
            content: ValueListenableBuilder<double>(
              valueListenable: progress,
              builder: (_, v, __) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LinearProgressIndicator(value: v),
                  Text('${(v * 100).round()}%'),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => FFmpegKit.cancel(),
                child: const Text('Batalkan'),
              ),
            ],
          ),
        ),
      );
      final done = await _run(
        exportArgs(
          p.video,
          out,
          p.segments,
          p.options,
          hasAudio,
          music: p.music.existsSync() ? p.music.path : null,
          captions: captions,
        ),
        (ms) =>
            progress.value = (ms / 1000 / expected).clamp(0.0, 1.0).toDouble(),
      );
      if (done == null) throw Exception('Ekspor dibatalkan');
      if (!done) throw Exception('FFmpeg gagal merender video ini');
      final info = (await FFprobeKit.getMediaInformation(out))
          .getMediaInformation();
      if ((double.tryParse(info?.getDuration() ?? '') ?? 0) <= 0) {
        throw Exception('File hasil tidak valid');
      }
      await Gal.putVideo(out, album: 'Vision AI Studio');
      if (mounted)
        toast(context, 'Tersimpan di Galeri, album Vision AI Studio');
    } catch (e) {
      if (mounted) toast(context, '$e');
    } finally {
      if (dialogOpen && mounted) Navigator.of(context).pop();
      if (out != null && await File(out).exists()) await File(out).delete();
      for (final c in captions) {
        if (await File(c.png).exists()) await File(c.png).delete();
      }
    }
  }

  /// true = berhasil, false = gagal, null = dibatalkan.
  Future<bool?> _run(List<String> args, void Function(num) onTime) async {
    final result = Completer<bool?>();
    await FFmpegKit.executeWithArgumentsAsync(
      args,
      (session) async {
        final code = await session.getReturnCode();
        result.complete(
          ReturnCode.isCancel(code) ? null : ReturnCode.isSuccess(code),
        );
      },
      null,
      (stats) => onTime(stats.getTime()),
    );
    return result.future;
  }

  Widget tool(IconData icon, String label, VoidCallback? onTap) => TextButton(
    onPressed: working ? null : onTap,
    child: Column(children: [Icon(icon), Text(label)]),
  );

  Widget timeline() => SizedBox(
    height: 56,
    child: LayoutBuilder(
      builder: (_, box) => Stack(
        children: [
          for (var i = 0; i < p.segments.length; i++)
            Positioned(
              left: p.segments[i].start / total * box.maxWidth,
              width: (p.segments[i].length / total * box.maxWidth - 2)
                  .clamp(2.0, box.maxWidth)
                  .toDouble(),
              top: 4,
              bottom: 4,
              child: GestureDetector(
                onTap: () {
                  setState(() => selected = i);
                  seek(p.segments[i].start);
                },
                child: ColoredBox(
                  color: i == selected ? blue : violet.withAlpha(150),
                ),
              ),
            ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(p.name, overflow: TextOverflow.ellipsis),
      actions: [
        TextButton(
          onPressed: working || !video.value.isInitialized ? null : export,
          child: const Text('Ekspor'),
        ),
      ],
    ),
    body: !video.value.isInitialized
        ? const Center(child: CircularProgressIndicator())
        : SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: video.value.aspectRatio,
                      child: Stack(
                        alignment: const Alignment(0, 0.85),
                        children: [
                          VideoPlayer(video),
                          ValueListenableBuilder(
                            valueListenable: video,
                            builder: (_, v, __) => captionAt(position).isEmpty
                                ? const SizedBox()
                                : ColoredBox(
                                    color: Colors.black54,
                                    child: Padding(
                                      padding: const EdgeInsets.all(6),
                                      child: Text(
                                        captionAt(position),
                                        textAlign: TextAlign.center,
                                      ),
                                    ),
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                ValueListenableBuilder(
                  valueListenable: video,
                  builder: (_, v, __) => Row(
                    children: [
                      IconButton(
                        tooltip: v.isPlaying ? 'Jeda' : 'Putar',
                        icon: Icon(
                          v.isPlaying ? Icons.pause : Icons.play_arrow,
                        ),
                        onPressed: () async {
                          if (v.isPlaying) return video.pause();
                          if (position >= p.segments.last.end - 0.1) {
                            await seek(p.segments.first.start);
                          }
                          await video.play();
                        },
                      ),
                      Expanded(
                        child: Slider(
                          value: position.clamp(0.0, total).toDouble(),
                          max: total,
                          onChanged: seek,
                        ),
                      ),
                      Text('${position.toStringAsFixed(1)} dtk  '),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: timeline(),
                ),
                Wrap(
                  alignment: WrapAlignment.center,
                  children: [
                    tool(Icons.subtitles, 'Teks', editText),
                    tool(Icons.content_cut, 'Split', () {
                      final next = splitAt(p.segments, position);
                      if (next.length == p.segments.length) {
                        toast(context, 'Geser ke tengah segmen untuk memotong');
                      } else {
                        change(next);
                      }
                    }),
                    tool(
                      Icons.delete,
                      'Hapus',
                      p.segments.length < 2
                          ? null
                          : () => change([...p.segments]..removeAt(selected)),
                    ),
                    tool(
                      Icons.undo,
                      'Undo',
                      undo.isEmpty
                          ? null
                          : () {
                              redo.add(p.segments);
                              apply(undo.removeLast());
                            },
                    ),
                    tool(
                      Icons.redo,
                      'Redo',
                      redo.isEmpty
                          ? null
                          : () {
                              undo.add(p.segments);
                              apply(redo.removeLast());
                            },
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: FilledButton.icon(
                    onPressed: working ? null : autoEdit,
                    icon: const Icon(Icons.auto_awesome),
                    label: Text(
                      working ? 'Menganalisis…' : 'Generate Professional Video',
                    ),
                  ),
                ),
              ],
            ),
          ),
  );
}
