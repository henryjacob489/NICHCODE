import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

enum SignatureScanKind { signature, stamp }

/// Processes captured or uploaded photos of signatures and school stamps into
/// lightweight, transparent-background PNGs suitable for PDF embedding.
class SignatureScanner {
  static final ImagePicker _picker = ImagePicker();

  /// Captures an image from [source] (camera or gallery) and returns a
  /// processed Base64-encoded PNG string, or `null` if cancelled.
  static Future<String?> pickAndScan({
    required ImageSource source,
    SignatureScanKind kind = SignatureScanKind.signature,
  }) async {
    final XFile? file = await _picker.pickImage(
      source: source,
      maxWidth: 1200,
      maxHeight: 1200,
      imageQuality: 92,
    );
    if (file == null) return null;

    final rawBytes = await file.readAsBytes();
    final pngBytes = processRawBytes(rawBytes, kind: kind);
    if (pngBytes == null) return null;

    return base64Encode(pngBytes);
  }

  /// Removes white/near-white paper backgrounds, trims empty margins, resizes
  /// to compact dimensions, and returns PNG bytes.
  static Uint8List? processRawBytes(
    Uint8List rawBytes, {
    SignatureScanKind kind = SignatureScanKind.signature,
  }) {
    final decoded = img.decodeImage(rawBytes);
    if (decoded == null) return null;

    final oriented = img.bakeOrientation(decoded);

    final int targetMaxWidth = kind == SignatureScanKind.stamp ? 240 : 360;
    final int targetMaxHeight = kind == SignatureScanKind.stamp ? 240 : 130;

    final img.Image resized = (oriented.width > targetMaxWidth ||
            oriented.height > targetMaxHeight)
        ? img.copyResize(
            oriented,
            width: oriented.width >= oriented.height ? targetMaxWidth : null,
            height: oriented.height > oriented.width ? targetMaxHeight : null,
            interpolation: img.Interpolation.average,
          )
        : oriented;

    final out = img.Image(
      width: resized.width,
      height: resized.height,
      numChannels: 4,
    );

    int minX = out.width;
    int minY = out.height;
    int maxX = -1;
    int maxY = -1;

    // Paper-background removal & ink contrast enhancement
    for (int y = 0; y < resized.height; y++) {
      for (int x = 0; x < resized.width; x++) {
        final pixel = resized.getPixel(x, y);
        final num a = pixel.a;
        if (a < 20) {
          out.setPixelRgba(x, y, 255, 255, 255, 0);
          continue;
        }

        final int r = pixel.r.toInt();
        final int g = pixel.g.toInt();
        final int b = pixel.b.toInt();

        // Perceived luminance (0..255)
        final double luminance = 0.299 * r + 0.587 * g + 0.114 * b;

        if (luminance > 210) {
          // Near-white paper -> transparent
          out.setPixelRgba(x, y, 255, 255, 255, 0);
        } else {
          // Soft anti-aliased edge for light gray strokes, solid for dark ink
          final int alpha = luminance > 175
              ? (((210 - luminance) / 35.0) * 255).round().clamp(40, 255)
              : 255;

          // Slightly deepen ink color so faint pen/stamp scans read crisply
          final int dr = (r * 0.85).round().clamp(0, 255);
          final int dg = (g * 0.85).round().clamp(0, 255);
          final int db = (b * 0.85).round().clamp(0, 255);

          out.setPixelRgba(x, y, dr, dg, db, alpha);

          if (x < minX) minX = x;
          if (y < minY) minY = y;
          if (x > maxX) maxX = x;
          if (y > maxY) maxY = y;
        }
      }
    }

    // Trim transparent margins with a small 6px breathing pad
    img.Image finalImage = out;
    if (maxX >= minX && maxY >= minY) {
      const int pad = 6;
      final int cropX = (minX - pad).clamp(0, out.width - 1);
      final int cropY = (minY - pad).clamp(0, out.height - 1);
      final int cropW = ((maxX + pad) - cropX + 1).clamp(1, out.width - cropX);
      final int cropH = ((maxY + pad) - cropY + 1).clamp(1, out.height - cropY);
      finalImage = img.copyCrop(
        out,
        x: cropX,
        y: cropY,
        width: cropW,
        height: cropH,
      );
    }

    return Uint8List.fromList(img.encodePng(finalImage));
  }

  /// Safely decodes a Base64 PNG string into raw bytes, or returns `null`.
  static Uint8List? decodeBase64(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    try {
      return base64Decode(value.trim());
    } catch (_) {
      return null;
    }
  }
}

/// Reusable UI card for snapping/uploading and previewing a signature or stamp.
class SignatureCaptureCard extends StatefulWidget {
  const SignatureCaptureCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.base64Value,
    required this.onChanged,
    this.kind = SignatureScanKind.signature,
    this.requiredField = false,
  });

  final String title;
  final String subtitle;
  final String? base64Value;
  final ValueChanged<String?> onChanged;
  final SignatureScanKind kind;
  final bool requiredField;

  @override
  State<SignatureCaptureCard> createState() => _SignatureCaptureCardState();
}

class _SignatureCaptureCardState extends State<SignatureCaptureCard> {
  bool _processing = false;

  Future<void> _capture(ImageSource source) async {
    if (_processing) return;
    setState(() => _processing = true);
    try {
      final scanned = await SignatureScanner.pickAndScan(
        source: source,
        kind: widget.kind,
      );
      if (scanned != null && mounted) {
        widget.onChanged(scanned);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not scan image: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _processing = false);
    }
  }

  /// Opens the writing pad so the signature can be drawn with a finger or
  /// stylus, like "Insert signature" in WPS / Word.
  Future<void> _write() async {
    if (_processing) return;
    final result = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => SignaturePadScreen(title: widget.title),
      ),
    );
    if (result != null && mounted) {
      widget.onChanged(result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bytes = SignatureScanner.decodeBase64(widget.base64Value);
    final isStamp = widget.kind == SignatureScanKind.stamp;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  isStamp ? Icons.verified_outlined : Icons.draw_outlined,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.requiredField ? '${widget.title} *' : widget.title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                ),
                if (bytes != null)
                  IconButton(
                    tooltip: 'Remove',
                    icon: const Icon(Icons.delete_outline, size: 20),
                    onPressed: _processing ? null : () => widget.onChanged(null),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              widget.subtitle,
              style: TextStyle(fontSize: 12.5, color: Colors.grey.shade700),
            ),
            const SizedBox(height: 12),
            Container(
              height: isStamp ? 120 : 96,
              width: double.infinity,
              decoration: BoxDecoration(
                color: Colors.grey.shade50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.grey.shade300),
              ),
              alignment: Alignment.center,
              child: _processing
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2.2),
                    )
                  : bytes != null
                      ? Padding(
                          padding: const EdgeInsets.all(8),
                          child: Image.memory(bytes, fit: BoxFit.contain),
                        )
                      : Text(
                          isStamp
                              ? 'No stamp scanned yet'
                              : 'Tap Write and sign with your finger',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade600,
                          ),
                        ),
            ),
            const SizedBox(height: 12),
            if (isStamp)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed:
                          _processing ? null : () => _capture(ImageSource.camera),
                      icon: const Icon(Icons.camera_alt_outlined, size: 18),
                      label: const Text('Snap / Scan'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _processing
                          ? null
                          : () => _capture(ImageSource.gallery),
                      icon: const Icon(Icons.upload_file_outlined, size: 18),
                      label: const Text('Upload'),
                    ),
                  ),
                ],
              )
            else
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _processing ? null : _write,
                  icon: const Icon(Icons.draw_outlined, size: 18),
                  label: Text((widget.base64Value ?? '').isEmpty ? 'Write signature' : 'Write again'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Writing pad: draw a signature directly with a finger, stylus or mouse.
// Produces the same transparent PNG (as Base64) as a scanned signature, so the
// profile, report cards and results compiler all use it unchanged.
// ---------------------------------------------------------------------------

class _Stroke {
  _Stroke(this.color, this.width) : points = <Offset>[];
  final Color color;
  final double width;
  final List<Offset> points;
}

void _paintStrokes(Canvas canvas, List<_Stroke> strokes) {
  for (final stroke in strokes) {
    if (stroke.points.isEmpty) continue;
    final paint = Paint()
      ..color = stroke.color
      ..strokeWidth = stroke.width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke
      ..isAntiAlias = true;
    if (stroke.points.length == 1) {
      // A single tap becomes a dot.
      canvas.drawCircle(
        stroke.points.first,
        stroke.width / 2,
        paint..style = PaintingStyle.fill,
      );
      continue;
    }
    final path = Path()..moveTo(stroke.points.first.dx, stroke.points.first.dy);
    for (var i = 1; i < stroke.points.length - 1; i++) {
      final p = stroke.points[i];
      final next = stroke.points[i + 1];
      // Curve through midpoints so handwriting looks smooth, not jagged.
      path.quadraticBezierTo(
        p.dx,
        p.dy,
        (p.dx + next.dx) / 2,
        (p.dy + next.dy) / 2,
      );
    }
    path.lineTo(stroke.points.last.dx, stroke.points.last.dy);
    canvas.drawPath(path, paint);
  }
}

class _PadPainter extends CustomPainter {
  _PadPainter(this.strokes, this.revision);
  final List<_Stroke> strokes;
  final int revision;

  @override
  void paint(Canvas canvas, Size size) => _paintStrokes(canvas, strokes);

  @override
  bool shouldRepaint(covariant _PadPainter old) => old.revision != revision;
}

class SignaturePadScreen extends StatefulWidget {
  const SignaturePadScreen({super.key, this.title = 'Signature'});
  final String title;

  @override
  State<SignaturePadScreen> createState() => _SignaturePadScreenState();
}

class _SignaturePadScreenState extends State<SignaturePadScreen> {
  static const List<Color> _inks = [Color(0xFF111111), Color(0xFF1A3A8F)];

  final List<_Stroke> _strokes = [];
  int _revision = 0;
  Color _ink = _inks.first;
  double _width = 3;
  bool _saving = false;

  void _start(Offset p) {
    _strokes.add(_Stroke(_ink, _width)..points.add(p));
    setState(() => _revision++);
  }

  void _extend(Offset p) {
    if (_strokes.isEmpty) return;
    _strokes.last.points.add(p);
    setState(() => _revision++);
  }

  void _undo() {
    if (_strokes.isEmpty) return;
    _strokes.removeLast();
    setState(() => _revision++);
  }

  void _clear() {
    _strokes.clear();
    setState(() => _revision++);
  }

  Future<String?> _export() async {
    final pts = _strokes.expand((s) => s.points).toList();
    if (pts.isEmpty) return null;
    var minX = pts.first.dx, maxX = pts.first.dx;
    var minY = pts.first.dy, maxY = pts.first.dy;
    for (final p in pts) {
      minX = math.min(minX, p.dx);
      maxX = math.max(maxX, p.dx);
      minY = math.min(minY, p.dy);
      maxY = math.max(maxY, p.dy);
    }
    final thickest = _strokes.map((s) => s.width).reduce(math.max);
    final pad = 6 + thickest / 2;
    final rect = Rect.fromLTRB(minX - pad, minY - pad, maxX + pad, maxY + pad);

    // Same compact size the scanned signatures use (360 x 130 at most).
    final scale = math.min(360 / rect.width, 130 / rect.height).clamp(0.5, 2.0).toDouble();
    final outW = (rect.width * scale).ceil().clamp(1, 1600);
    final outH = (rect.height * scale).ceil().clamp(1, 1600);

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.scale(scale);
    canvas.translate(-rect.left, -rect.top);
    _paintStrokes(canvas, _strokes);
    final picture = recorder.endRecording();
    final image = await picture.toImage(outW, outH);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    picture.dispose();
    image.dispose();
    if (data == null) return null;
    return base64Encode(data.buffer.asUint8List());
  }

  Future<void> _done() async {
    if (_saving) return;
    if (_strokes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please write your signature first.')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final result = await _export();
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save the signature: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          IconButton(
            tooltip: 'Undo',
            icon: const Icon(Icons.undo),
            onPressed: _strokes.isEmpty ? null : _undo,
          ),
          IconButton(
            tooltip: 'Clear',
            icon: const Icon(Icons.delete_outline),
            onPressed: _strokes.isEmpty ? null : _clear,
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Text(
                'Write your signature in the box below with your finger or stylus.',
                style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade400),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Stack(
                      children: [
                        // Guide line to sign on (not part of the saved image).
                        Positioned(
                          left: 20,
                          right: 20,
                          bottom: 56,
                          child: Divider(color: Colors.grey.shade400, height: 1),
                        ),
                        if (_strokes.isEmpty)
                          Center(
                            child: Text(
                              'Sign here',
                              style: TextStyle(fontSize: 22, color: Colors.grey.shade300),
                            ),
                          ),
                        Positioned.fill(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onPanStart: (d) => _start(d.localPosition),
                            onPanUpdate: (d) => _extend(d.localPosition),
                            child: CustomPaint(
                              painter: _PadPainter(_strokes, _revision),
                              size: Size.infinite,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Text('Ink', style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(width: 10),
                  for (final c in _inks)
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: GestureDetector(
                        onTap: () => setState(() => _ink = c),
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: c,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: _ink == c ? Colors.amber : Colors.transparent,
                              width: 3,
                            ),
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(width: 6),
                  const Text('Thickness', style: TextStyle(fontWeight: FontWeight.w600)),
                  Expanded(
                    child: Slider(
                      value: _width,
                      min: 1.5,
                      max: 7,
                      onChanged: (v) => setState(() => _width = v),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _saving ? null : _done,
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.check),
                  label: const Text('Use this signature'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
