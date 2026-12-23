import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'edit_plan.dart';

/// Buat satu PNG transparan untuk tiap segmen yang punya teks.
Future<List<Caption>> renderCaptions(
  List<Segment> segments,
  int shortSide,
  String folder,
) async {
  final out = <Caption>[];
  var time = 0.0;
  for (var i = 0; i < segments.length; i++) {
    final s = segments[i];
    if (s.text.trim().isNotEmpty) {
      // Lebar video selalu minimal sebesar sisi pendek.
      final width = shortSide * 0.92;
      final painter = TextPainter(
        text: TextSpan(
          text: s.text.trim(),
          style: TextStyle(
            color: const Color(0xFFFFFFFF),
            fontSize: shortSide * 0.052,
            fontWeight: FontWeight.bold,
          ),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
        maxLines: 3,
        ellipsis: '…',
      )..layout(minWidth: width - 24, maxWidth: width - 24);
      final height = painter.height + 24;
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      canvas.drawRRect(
        RRect.fromLTRBR(0, 0, width, height, const Radius.circular(14)),
        Paint()..color = const Color(0xB3000000),
      );
      painter.paint(canvas, const Offset(12, 12));
      final picture = recorder.endRecording();
      final image = await picture.toImage(width.ceil(), height.ceil());
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      picture.dispose();
      final file = File('$folder/caption_$i.png');
      await file.writeAsBytes(data!.buffer.asUint8List());
      out.add(Caption(file.path, time, time + s.length));
    }
    time += s.length;
  }
  return out;
}
