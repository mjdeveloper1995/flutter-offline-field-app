import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// Opens a signature pad and returns the drawing as a PNG.
Future<Uint8List?> showSignaturePad(BuildContext context) =>
    showDialog<Uint8List>(
      context: context,
      builder: (_) => const _SignatureDialog(),
    );

class _SignatureDialog extends StatefulWidget {
  const _SignatureDialog();

  @override
  State<_SignatureDialog> createState() => _SignatureDialogState();
}

class _SignatureDialogState extends State<_SignatureDialog> {
  final _strokes = <List<Offset>>[];
  static const _size = Size(320, 180);

  Future<Uint8List> _export() async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawRect(Offset.zero & _size, Paint()..color = Colors.white);
    SignaturePainter(_strokes, Colors.black).paint(canvas, _size);
    final image = await recorder.endRecording().toImage(
      _size.width.toInt(),
      _size.height.toInt(),
    );
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Customer signature'),
    content: Container(
      width: _size.width,
      height: _size.height,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: GestureDetector(
        onPanStart: (d) => setState(() => _strokes.add([d.localPosition])),
        onPanUpdate: (d) => setState(() => _strokes.last.add(d.localPosition)),
        child: CustomPaint(painter: SignaturePainter(_strokes, Colors.black)),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => setState(_strokes.clear),
        child: const Text('Clear'),
      ),
      FilledButton(
        onPressed: _strokes.isEmpty
            ? null
            : () async {
                final png = await _export();
                if (context.mounted) Navigator.of(context).pop(png);
              },
        child: const Text('Save'),
      ),
    ],
  );
}

class SignaturePainter extends CustomPainter {
  SignaturePainter(this.strokes, this.color);
  final List<List<Offset>> strokes;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final stroke in strokes) {
      if (stroke.length == 1) {
        canvas.drawCircle(stroke.first, 1.5, paint..style = PaintingStyle.fill);
        paint.style = PaintingStyle.stroke;
        continue;
      }
      final path = Path()..moveTo(stroke.first.dx, stroke.first.dy);
      for (final p in stroke.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(SignaturePainter old) => true;
}
