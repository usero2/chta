import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import 'package:qr_flutter/qr_flutter.dart';

import 'contact_qr_files_stub.dart'
    if (dart.library.io) 'contact_qr_files_native.dart'
    if (dart.library.js_interop) 'contact_qr_files_web.dart'
    as platform;

bool get supportsContactQrImageImport => platform.supportsContactQrImageImport;
bool get supportsContactQrImageExport => platform.supportsContactQrImageExport;

Future<String?> readContactQrImage() => platform.readContactQrImage();

double contactQrMargin(double size, int modules, {int quietModules = 4}) =>
    size * quietModules / (modules + 2 * quietModules);

class ContactQrView extends StatefulWidget {
  const ContactQrView({required this.card, this.size = 260, super.key});
  final String card;
  final double size;
  @override
  State<ContactQrView> createState() => _ContactQrViewState();
}

// A page can be remounted while scrolling or changing tabs. Bound the cache
// so revisiting a contact card does not repeat mask selection on the UI thread.
final _qrJobs = <String, Future<QrImage>>{};

QrImage _calculateContactQr(String card) => QrImage(
  QrCode.fromData(data: card, errorCorrectLevel: QrErrorCorrectLevel.L),
);

Future<QrImage> prepareContactQr(String card) {
  final cached = _qrJobs.remove(card);
  if (cached != null) {
    _qrJobs[card] = cached;
    return cached;
  }
  final pending = compute(_calculateContactQr, card);
  _qrJobs[card] = pending;
  if (_qrJobs.length > 8) _qrJobs.remove(_qrJobs.keys.first);
  // Failed jobs should be retryable on the next visit.
  pending.then<void>(
    (_) {},
    onError: (Object error, StackTrace stack) {
      if (identical(_qrJobs[card], pending)) _qrJobs.remove(card);
    },
  );
  return pending;
}

class _ContactQrViewState extends State<ContactQrView> {
  late Future<QrImage> _matrix = prepareContactQr(widget.card);

  @override
  void didUpdateWidget(covariant ContactQrView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.card != widget.card) _matrix = prepareContactQr(widget.card);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'qr code',
    child: SizedBox.square(
      dimension: widget.size,
      child: RepaintBoundary(
        child: FutureBuilder<QrImage>(
          key: ValueKey(widget.card),
          future: _matrix,
          builder: (context, snapshot) {
            if (snapshot.hasData) {
              return CustomPaint(
                painter: _ContactQrPainter(widget.card, snapshot.data!),
                isComplex: true,
              );
            }
            return const ColoredBox(color: Colors.white);
          },
        ),
      ),
    ),
  );
}

class _ContactQrPainter extends CustomPainter {
  _ContactQrPainter(this.card, this.image);
  final String card;
  final QrImage image;

  @override
  void paint(Canvas canvas, Size size) {
    final edge = size.shortestSide;
    final margin = contactQrMargin(edge, image.moduleCount);
    final module = (edge - 2 * margin) / image.moduleCount;
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    final ink = Paint()
      ..color = Colors.black
      ..isAntiAlias = false;
    // Do not round each module's width: cumulative rounding can erase the
    // quiet zone of dense codes at small display sizes.
    for (var row = 0; row < image.moduleCount; row++) {
      for (var col = 0; col < image.moduleCount; col++) {
        if (!image.isDark(row, col)) continue;
        canvas.drawRect(
          Rect.fromLTRB(
            margin + col * module,
            margin + row * module,
            margin + (col + 1) * module,
            margin + (row + 1) * module,
          ),
          ink,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_ContactQrPainter oldDelegate) => oldDelegate.card != card;
}

Future<Uint8List> encodeContactQrImage(String card) async {
  const pixels = 1200;
  final qr = await prepareContactQr(card);
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  _ContactQrPainter(card, qr).paint(canvas, ui.Size.square(pixels.toDouble()));
  final picture = recorder.endRecording();
  final image = await picture.toImage(pixels, pixels);
  try {
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    if (bytes == null) throw StateError('Unable to render the contact QR');
    return bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes);
  } finally {
    image.dispose();
    picture.dispose();
  }
}

Future<void> saveContactQrImage(String card) async =>
    platform.saveContactQrImage(await encodeContactQrImage(card));
