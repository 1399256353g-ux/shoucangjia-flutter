import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';

import 'unit_fraction.dart';

/// Keep the last request inside the video, away from the EOF transition.
Duration previewPosition(Duration duration, double fraction) {
  final ms = duration.inMilliseconds;
  if (ms <= 0) return Duration.zero;
  final end = ms > 80 ? ms - 80 : 0;
  final target = (ms * unitFraction(fraction)).round();
  return Duration(milliseconds: target > end ? end : target);
}

/// Only one outstanding decode and one replaceable trailing target.
class PreviewQueue {
  PreviewQueue(this.capture);

  final Future<void> Function(Duration) capture;
  Duration? _pending;
  Duration? _last;
  Timer? _timer;
  bool _busy = false;
  bool _closed = false;

  void request(Duration target) {
    if (_closed) return;
    _pending = target == _last ? null : target;
    _schedule();
  }

  // Opening a network source may take longer than the throttle interval.
  // Consume subsequent moves before the first seek, without a second wait.
  Duration takeLatest(Duration current) {
    final next = _pending ?? current;
    _pending = null;
    _last = next;
    return next;
  }

  void _schedule() {
    if (_closed || _busy || _timer != null || _pending == null) return;
    _timer = Timer(Duration(milliseconds: _last == null ? 60 : 120), () async {
      _timer = null;
      if (_pending == null) return;
      final next = takeLatest(_pending!);
      _busy = true;
      try {
        await capture(next);
      } finally {
        _busy = false;
        _schedule();
      }
    });
  }

  void close() {
    _closed = true;
    _timer?.cancel();
    _pending = null;
  }
}

class VideoScrubPreview extends StatefulWidget {
  const VideoScrubPreview({
    super.key,
    required this.media,
    required this.target,
  });

  final Media media;
  final Duration target;

  @override
  State<VideoScrubPreview> createState() => _VideoScrubPreviewState();
}

class _VideoScrubPreviewState extends State<VideoScrubPreview> {
  late final _queue = PreviewQueue(_capture);
  NativePlayer? _decoder;
  MemoryImage? _image;
  bool _failed = false;
  bool _closed = false;
  Completer<void>? _change;
  Future<void>? _running;

  @override
  void initState() {
    super.initState();
    _queue.request(widget.target);
  }

  @override
  void didUpdateWidget(VideoScrubPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.target != oldWidget.target) _queue.request(widget.target);
  }

  void _signal() {
    _change?.complete();
    _change = null;
  }

  Future<void> _capture(Duration target) => _running = _read(target);

  void _replaceFrame(Uint8List? frame) {
    final previous = _image;
    _image = frame == null ? null : MemoryImage(frame);
    if (previous != null) unawaited(previous.evict());
  }

  Future<void> _read(Duration target) async {
    try {
      var decoder = _decoder;
      if (decoder == null) {
        final player = Player(configuration: const PlayerConfiguration(
          muted: true,
          vo: 'null',
          bufferSize: 2 * 1024 * 1024,
        ));
        decoder = player.platform as NativePlayer;
        _decoder = decoder;
        // No texture, audio device or disk cache. Scale before JPEG encoding.
        // NativePlayer defaults to vid=no until a VideoController attaches.
        // This offscreen player has no controller.
        await decoder.setProperty('vid', 'auto');
        await decoder.setProperty('aid', 'no');
        await decoder.setProperty('cache-on-disk', 'no');
        await decoder.setProperty('vf', 'scale=256:-2');
        await decoder.observeProperty('seeking', (_) async => _signal());
        player.stream.duration.listen((_) => _signal());
        player.stream.error.listen((_) {
          _failed = true;
          _signal();
        });
        if (_closed) return;
        await decoder.open(widget.media, play: false, synchronized: false);
        while (!_closed && !_failed && player.state.duration <= Duration.zero) {
          await (_change = Completer<void>()).future;
        }
        if (_closed || _failed) return;
        target = _queue.takeLatest(target);
      }
      if (_closed || _failed) return;
      // media_kit uses a global lock. This private decoder is serialized by
      // PreviewQueue and disposed only after the in-flight screenshot exits.
      await decoder.seek(target, synchronized: false);
      while (!_closed && !_failed) {
        final changed = _change = Completer<void>();
        if (await decoder.getProperty('seeking') == 'no') break;
        await changed.future;
      }
      if (_closed || _failed) return;
      final frame = await decoder.screenshot(synchronized: false);
      if (!_closed) setState(() => _replaceFrame(frame));
    } catch (_) {
      _failed = true;
    } finally {
      if (!_closed && _failed) setState(() => _replaceFrame(null));
    }
  }

  @override
  void dispose() {
    _closed = true;
    _queue.close();
    _replaceFrame(null);
    _signal();
    final decoder = _decoder;
    if (decoder != null) {
      unawaited(_running!.then((_) => decoder.dispose(synchronized: false)));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    if (image == null) {
      return Icon(_failed ? Icons.videocam_off_outlined : Icons.movie_outlined,
          color: Colors.white70);
    }
    return Image(
        image: image,
        fit: BoxFit.contain,
        gaplessPlayback: true,
        errorBuilder: (_, __, ___) =>
            const Icon(Icons.videocam_off_outlined, color: Colors.white70));
  }
}
