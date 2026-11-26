import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

/// Full-screen image viewer (port of `FullScreenImageActivity` + `ZoomableImageView`).
///
/// The image is scaled to fill the screen (letterboxed, never cropped), whatever its pixel
/// size. Pinch or scroll to zoom, drag to pan, double-tap to toggle 2.5x zoom on that spot.
class FullScreenImageScreen extends StatefulWidget {
  const FullScreenImageScreen({super.key, required this.url});

  final String url;

  @override
  State<FullScreenImageScreen> createState() => _FullScreenImageScreenState();
}

class _FullScreenImageScreenState extends State<FullScreenImageScreen> {
  static const _doubleTapScale = 2.5;

  final _controller = TransformationController();
  Offset _doubleTapAt = Offset.zero;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _toggleZoom() {
    if (_controller.value.getMaxScaleOnAxis() > 1.01) {
      _controller.value = Matrix4.identity();
    } else {
      // Zoom in around the tapped point.
      final p = _doubleTapAt;
      _controller.value = Matrix4.identity()
        ..translateByDouble(-p.dx * (_doubleTapScale - 1), -p.dy * (_doubleTapScale - 1), 0, 1)
        ..scaleByDouble(_doubleTapScale, _doubleTapScale, 1, 1);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        body: Stack(children: [
          Positioned.fill(
            child: GestureDetector(
              onDoubleTapDown: (d) => _doubleTapAt = d.localPosition,
              onDoubleTap: _toggleZoom,
              child: InteractiveViewer(
                transformationController: _controller,
                minScale: 1,
                maxScale: 5,
                child: SizedBox.expand(
                  child: CachedNetworkImage(
                    imageUrl: widget.url,
                    // Fill the screen even when the uploaded image is small.
                    fit: BoxFit.contain,
                    width: double.infinity,
                    height: double.infinity,
                    placeholder: (_, _) => const Center(child: CircularProgressIndicator(color: Colors.white)),
                    errorWidget: (_, _, _) => const Center(
                        child: Text('Failed to load image', style: TextStyle(color: Colors.white70))),
                  ),
                ),
              ),
            ),
          ),
          // Positioned, not a plain child: a Stack sizes itself to its non-positioned
          // children, so an unpositioned button shrank the whole viewer to the button's size.
          Positioned(
            top: 0,
            left: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: IconButton.filledTonal(
                  tooltip: 'Close',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ),
            ),
          ),
        ]),
      );
}
