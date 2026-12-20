import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';

/// Keep the last request inside the video, away from the EOF transition.
Duration previewPosition(Duration duration, double fraction) {
  final ms = duration.inMilliseconds;
  if (ms <= 0 || !fraction.isFinite) return Duration.zero;
  final end = ms > 80 ? ms - 80 : 0;
  return Duration(milliseconds: (ms * fraction.clamp(0, 1)).round().clamp(0, end).toInt());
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

  void _schedule() {
    if (_closed || _busy || _timer != null || _pending == null) return;
    _timer = Timer(Duration(milliseconds: _last == null ? 60 : 120), () async {
      _timer = null;
      final next = _pending;
      if (next == null) return;
      _pending = null;
      _last = next;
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
  Uint8List? _bytes;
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
        // Opening over the network can outlast several pointer updates.
        if (_closed || _failed) return;
        if (widget.target != target) return;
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
      if (!_closed) setState(() => _bytes = frame);
    } catch (_) {
      _failed = true;
    } finally {
      if (!_closed && _failed) setState(() => _bytes = null);
    }
  }

  @override
  void dispose() {
    _closed = true;
    _queue.close();
    _signal();
    final decoder = _decoder;
    if (decoder != null) {
      unawaited(_running!.then((_) => decoder.dispose(synchronized: false)));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    if (bytes == null) {
      return Icon(_failed ? Icons.videocam_off_outlined : Icons.movie_outlined,
          color: Colors.white70);
    }
    return Image.memory(bytes,
        fit: BoxFit.contain,
        gaplessPlayback: true,
        errorBuilder: (_, __, ___) =>
            const Icon(Icons.videocam_off_outlined, color: Colors.white70));
  }
}
