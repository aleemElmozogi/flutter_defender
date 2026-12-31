import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

typedef CaptureBackdropSender =
    Future<void> Function(Uint8List? rgba, int width, int height);

/// Keeps a small, blurred copy of the screen on the native side while a guard
/// is active, so iOS can show it in captures in place of the secured content.
///
/// The image is already downscaled and blurred when it leaves Dart. It is
/// refreshed only after the app draws a frame, at most once per [interval].
class CaptureBackdropController {
  CaptureBackdropController(
    this._send, {
    @visibleForTesting Future<ui.Image?> Function()? capture,
  }) : _captureOverride = capture;

  static const Duration interval = Duration(milliseconds: 500);

  /// Logical pixels represented by one pixel of the copy.
  static const double downscale = 8;

  final CaptureBackdropSender _send;
  final Future<ui.Image?> Function()? _captureOverride;

  bool _frameCallbackRegistered = false;
  bool _active = false;
  bool _capturing = false;
  bool _refreshWanted = false;
  int _generation = 0;
  double _blurSigma = 0;
  Timer? _timer;

  bool get isActive => _active;

  void start({required double blurSigma}) {
    _blurSigma = blurSigma;
    if (_active) {
      return;
    }
    _active = true;
    _generation++;
    if (!_frameCallbackRegistered) {
      _frameCallbackRegistered = true;
      SchedulerBinding.instance.addPersistentFrameCallback((_) => _schedule());
    }
    _schedule(delay: Duration.zero);
  }

  void stop() {
    if (!_active) {
      return;
    }
    _active = false;
    _generation++;
    _timer?.cancel();
    _timer = null;
    _refreshWanted = false;
    unawaited(_trySend(null, 0, 0));
  }

  void _schedule({Duration delay = interval}) {
    if (!_active || _timer != null) {
      return;
    }
    _timer = Timer(delay, () {
      _timer = null;
      unawaited(_refresh());
    });
  }

  Future<void> _refresh() async {
    if (_capturing) {
      _refreshWanted = true;
      return;
    }
    _capturing = true;
    final int generation = _generation;
    bool refreshed = false;
    try {
      final ui.Image? image = await (_captureOverride ?? _captureBlurred)
          .call();
      if (image != null) {
        try {
          final ByteData? data = await image.toByteData();
          if (data != null && generation == _generation) {
            await _send(data.buffer.asUint8List(), image.width, image.height);
            refreshed = true;
          }
        } finally {
          image.dispose();
        }
      }
    } catch (_) {
      // Handled below, like any other refresh without a copy.
    } finally {
      if (!refreshed && generation == _generation) {
        // The installed copy may show an earlier page. Without one, captures
        // fall back to black.
        await _trySend(null, 0, 0);
      }
      _capturing = false;
      if (_refreshWanted) {
        _refreshWanted = false;
        _schedule();
      }
    }
  }

  Future<ui.Image?> _captureBlurred() async {
    final RenderView? view = RendererBinding.instance.renderViews.firstOrNull;
    // The root layer covers every route, unlike a single repaint boundary.
    // ignore: invalid_use_of_protected_member
    final ContainerLayer? layer = view?.layer;
    if (view == null || layer is! OffsetLayer) {
      return null;
    }
    final ui.Size physicalSize = view.flutterView.physicalSize;
    if (physicalSize.isEmpty) {
      return null;
    }
    final ui.Image source = await layer.toImage(
      ui.Offset.zero & physicalSize,
      pixelRatio: 1 / (view.flutterView.devicePixelRatio * downscale),
    );
    try {
      final double sigma = _blurSigma / downscale;
      final ui.PictureRecorder recorder = ui.PictureRecorder();
      ui.Canvas(recorder)
        ..drawColor(const ui.Color(0xFF000000), ui.BlendMode.src)
        ..drawImage(
          source,
          ui.Offset.zero,
          ui.Paint()
            ..imageFilter = ui.ImageFilter.blur(
              sigmaX: sigma,
              sigmaY: sigma,
              tileMode: ui.TileMode.clamp,
            ),
        );
      final ui.Picture picture = recorder.endRecording();
      try {
        return await picture.toImage(source.width, source.height);
      } finally {
        picture.dispose();
      }
    } finally {
      source.dispose();
    }
  }

  Future<void> _trySend(Uint8List? rgba, int width, int height) async {
    try {
      await _send(rgba, width, height);
    } catch (_) {
      // Capture styling is cosmetic; native protection does not depend on it.
    }
  }
}
