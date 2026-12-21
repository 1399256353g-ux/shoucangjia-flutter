import 'dart:async';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
// 1.3.1 exposes no public completion event for Android's surface reset.
// ignore: implementation_imports
import 'package:media_kit_video/src/video_controller/android_video_controller/android_video_controller.dart';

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
  late final _queue = PreviewQueue(_seek);
  late final Player _player;
  late final VideoController _controller;
  final _closed = Completer<void>();
  Future<void>? _running;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _player = Player(configuration: const PlayerConfiguration(
      muted: true,
      bufferSize: 2 * 1024 * 1024,
    ));
    _controller = VideoController(_player,
        configuration: const VideoControllerConfiguration(hwdec: 'no'));
    _queue.request(widget.target);
  }

  @override
  void didUpdateWidget(VideoScrubPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.target != oldWidget.target) _queue.request(widget.target);
  }

  Future<void> _open() async {
    await _controller.platform.future;
    if (_closed.isCompleted) return;
    final decoder = _player.platform! as NativePlayer;
    await decoder.setProperty('aid', 'no');
    await decoder.setProperty('cache-on-disk', 'no');
    await decoder.setProperty('hr-seek', 'yes');
    await decoder.setProperty('vf', 'scale=256:-2');
    if (_closed.isCompleted) return;
    await decoder.open(widget.media, play: false, synchronized: false);
  }

  Future<void> _waitForOutput() async {
    final output = await _controller.platform.future;
    if (output is! AndroidVideoController) {
      await Future.any([_controller.waitUntilFirstFrameRendered, _closed.future]);
      return;
    }

    // In 1.3.1 the first-frame completer can fire at SetSurfaceSize,
    // before the Resize callback. widListener queues its seek(0) on
    // this lock before our listener runs. Join that queue after binding.
    final bound = Completer<void>();
    void onSurface() {
      if ((output.wid.value ?? 0) != 0 && !bound.isCompleted) bound.complete();
    }

    output.wid.addListener(onSurface);
    try {
      onSurface();
      await Future.any([bound.future, _closed.future]);
      await output.lock.synchronized(() {});
    } finally {
      output.wid.removeListener(onSurface);
    }
  }

  Future<void> _seek(Duration target) =>
      _running = _present(target, first: _running == null);

  Future<void> _present(Duration target, {required bool first}) async {
    try {
      if (first) {
        await _open();
        if (_closed.isCompleted) return;
        await _waitForOutput();
        target = _queue.takeLatest(target);
      }
      if (_closed.isCompleted) return;
      // The paused texture updates when mpv presents the decoded frame.
      // Command completion alone says nothing about frame presentation.
      await _player.seek(target);
    } catch (_) {
      _queue.close();
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _queue.close();
    _closed.complete();
    unawaited(_release());
    super.dispose();
  }

  Future<void> _release() async {
    await _running;
    await _player.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return const Icon(Icons.videocam_off_outlined, color: Colors.white70);
    }
    return Video(
      controller: _controller,
      controls: NoVideoControls,
      wakelock: false,
      fit: BoxFit.contain,
      pauseUponEnteringBackgroundMode: false,
      resumeUponEnteringForegroundMode: false,
    );
  }
}
