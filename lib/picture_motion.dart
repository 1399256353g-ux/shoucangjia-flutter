import 'dart:async';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

/// 图集内的原生视频动图。音频始终由作品播放器管理。
class PictureMotion extends StatefulWidget {
  const PictureMotion({
    super.key,
    required this.url,
    required this.headers,
    required this.playing,
    required this.error,
  });

  final String url;
  final Map<String, String> headers;
  final bool playing;
  final Widget Function() error;

  @override
  State<PictureMotion> createState() => _PictureMotionState();
}

class _PictureMotionState extends State<PictureMotion> {
  final _player = Player();
  late final _controller = VideoController(_player);
  late final StreamSubscription<String> _errors;
  bool _ready = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _errors = _player.stream.error.listen((_) => _fail());
    unawaited(_open());
  }

  void _fail() {
    if (mounted && !_failed) setState(() => _failed = true);
  }

  Future<void> _open() async {
    try {
      await _player.setVolume(0);
      if (!mounted) return;
      final native = _player.platform;
      if (native is NativePlayer) await native.setProperty('aid', 'no');
      if (!mounted) return;
      await _player.open(Media(widget.url, httpHeaders: widget.headers), play: false);
      if (!mounted) return;
      await _player.setPlaylistMode(PlaylistMode.single);
      if (!mounted) return;
      _ready = true;
      if (widget.playing) await _player.play();
    } catch (_) {
      _fail();
    }
  }

  @override
  void didUpdateWidget(PictureMotion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_ready && oldWidget.playing != widget.playing) {
      unawaited(widget.playing ? _player.play() : _player.pause());
    }
  }

  @override
  void dispose() {
    unawaited(_errors.cancel());
    unawaited(_player.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _failed
      ? widget.error()
      : Video(
          controller: _controller,
          controls: NoVideoControls,
          fit: BoxFit.contain,
          pauseUponEnteringBackgroundMode: false,
          resumeUponEnteringForegroundMode: false,
        );
}
