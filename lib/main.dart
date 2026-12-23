import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

import 'editor.dart';
import 'edit_plan.dart';
import 'project.dart';

void main() => runApp(const App());

const violet = Color(0xFF9B4DFF), blue = Color(0xFF1FB6FF);

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Vision AI Studio',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: const Color(0xFF05060D),
      colorScheme: ColorScheme.fromSeed(
        seedColor: violet,
        brightness: Brightness.dark,
        secondary: blue,
        surface: const Color(0xFF101327),
      ),
    ),
    home: const Home(),
  );
}

void toast(BuildContext c, String text) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(text)));

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  List<Project> projects = [];
  bool busy = false;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    final p = await Project.all();
    if (mounted) setState(() => projects = p);
  }

  Future<void> open(Project p) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => Editor(project: p)),
    );
    await refresh();
  }

  Future<void> create() async {
    Directory? dir;
    try {
      final file = await ImagePicker().pickVideo(source: ImageSource.gallery);
      if (file == null) return;
      setState(() => busy = true);
      dir = await Directory(
        '${(await Project.root()).path}/${DateTime.now().millisecondsSinceEpoch}',
      ).create();
      final p = Project(dir, file.name, [], ExportOptions());
      await file.saveTo(p.video);
      final c = VideoPlayerController.file(File(p.video));
      await c.initialize();
      final seconds = c.value.duration.inMilliseconds / 1000;
      await c.dispose();
      if (seconds <= 0) throw const FormatException('Durasi video kosong');
      p.segments = [Segment(0, seconds)];
      await p.save();
      if (mounted) await open(p);
    } catch (e) {
      if (dir != null && await dir.exists()) await dir.delete(recursive: true);
      if (mounted) toast(context, 'Video tidak bisa diimpor: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> remove(Project p) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Hapus proyek?'),
        content: Text('${p.name} beserta salinan videonya akan dihapus.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (yes == true) {
      await p.dir.delete(recursive: true);
      await refresh();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Vision AI Studio'),
      actions: [
        IconButton(
          tooltip: 'Tentang',
          icon: const Icon(Icons.info_outline),
          onPressed: () => showAboutDialog(
            context: context,
            applicationName: 'VISION AI STUDIO ULTIMATE',
            applicationVersion: '1.2.0',
            applicationLegalese: '© 2026 AngkuRiz',
          ),
        ),
      ],
    ),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Image.asset('branding/logo.png', height: 200),
        const Text(
          'Intelligent Editing. Unlimited Creativity.',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: busy ? null : create,
          icon: const Icon(Icons.video_call),
          label: Text(busy ? 'Menyalin video…' : 'Import video'),
        ),
        if (busy) const LinearProgressIndicator(),
        const SizedBox(height: 16),
        if (projects.isEmpty)
          const Text(
            'Belum ada proyek. Import video untuk mulai.',
            textAlign: TextAlign.center,
          ),
        for (final p in projects)
          ListTile(
            leading: const Icon(Icons.movie, color: blue),
            title: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text('${p.segments.length} segmen'),
            onTap: () => open(p),
            trailing: IconButton(
              tooltip: 'Hapus',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => remove(p),
            ),
          ),
      ],
    ),
  );
}
