import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final source = File('lib/main.dart').readAsStringSync();

  test('方向到达保持锁定，过渡期间保留最后一次方向变化', () {
    final start = source.indexOf('void _syncFullscreenWithView()');
    final body = source.substring(start, source.indexOf('\n  }', start));
    expect(body, contains('screenModeOf(view.physicalSize)'));
    expect(body, isNot(contains('setPreferredOrientations')));
    expect(body, isNot(contains('_requestedOrientation = null')));
    expect(body, contains('_fsPending = want;'));
  });

  test('首个作品即应用方向策略，竖版图文/横屏视频可自动旋转', () {
    expect(source, contains('bool? _portraitVideo;'));
    expect(source, isNot(contains('bool _portraitVideo = false;')));
    expect(source, contains('DeviceOrientation.values'));
    final open = source.substring(source.indexOf('Future<void> open(int i,'),
        source.indexOf('Future<void> _refreshDrop', source.indexOf('Future<void> open(int i,')));
    expect(open.indexOf('_requestedOrientation = null;'),
        inInclusiveRange(0, open.indexOf('_syncPortraitVideo(') - 1));
    expect(source, contains('if (w[\'t\'] == \'v\') _syncPortraitVideo(a);'));
    expect(source, isNot(contains('seekBandHeight')));
    expect(source, contains('taskbar-seek-area'));
  });

  test('退出播放页时移动端一律恢复竖屏锁定', () {
    final marker =
        source.indexOf('播放器外的界面不跟随系统自动旋转：退出播放页后一律恢复竖屏锁定。');
    expect(marker, greaterThan(0));
    final start = source.lastIndexOf('void dispose()', marker);
    final body = source.substring(
        start, source.indexOf('_releasePlayerPool();', marker));
    expect(body, isNot(contains('_requestedOrientation != null || _portraitVideo')));
    expect(body, contains('if (Platform.isAndroid || Platform.isIOS)'));
    expect(body, contains('orientationsFor(ScreenMode.portrait)'));
  });

  test('iOS 邻槽只预载视频画面，活动槽交接或冷开时才选择音轨', () {
    expect(source, contains("!Platform.isIOS || work['t'] == 'v'"));
    expect(source, contains('_canParkMedia(_workAt(i))'));
    expect(source, contains('_mediaToken == my && _canParkMedia(w)'));
    expect(source, contains('await old.player.stop()'));
    final preload = source.indexOf('await slot.selectAudio(false)');
    expect(preload, inInclusiveRange(0, source.indexOf('await slot.player.open(')));
    final park = source.indexOf('await old.selectAudio(false)');
    final acquire = source.indexOf('await target.selectAudio(true)');
    expect(park, greaterThan(0));
    expect(acquire, greaterThan(park));
    expect(source.substring(park, acquire), contains('my != _openToken'));
    final cold = source.indexOf('await _active.selectAudio(true)');
    expect(cold, greaterThan(acquire));
    expect(source.indexOf('await player.open(', acquire), greaterThan(cold));
  });

  test('旧槽位停靠结束后先确认打开序号，再提交媒体身份', () {
    final park = source.indexOf('await old.player.pause();');
    final mute = source.indexOf('await old.audio.submit(() => old.player.setVolume(0));');
    final swap = source.indexOf('_slotActive = _slots.indexOf(target);');
    expect(mute, inInclusiveRange(0, park - 1));
    expect(swap, greaterThan(park));
    final commit = source.indexOf('_mediaToken = my;', park);
    expect(commit, greaterThan(park));
    expect(source.substring(park, commit), contains('if (my != _openToken) return;'));
  });

  test('停止旧媒体前断开订阅，冷开以暂停模式交给本页决定起播', () {
    final start = source.indexOf('Future<void> open(int i,');
    final body = source.substring(start, source.indexOf('Future<void> _refreshDrop', start));
    expect(body.indexOf('_unbindPlayer();'), inInclusiveRange(0, body.indexOf('await player.stop()')));
    expect(body, contains('play: false,'));
    expect(body, contains('_mediaToken == my && shouldAutoPlay'));
    expect(body, isNot(contains('jumpToPage(')));
    expect(source, contains('pageSnapping: false'));
    expect(source, contains('final settled = pc.page?.round()'));
  });

  test('延迟播放不会在调速后改用另一个活动槽位', () {
    final start = source.indexOf('await target.setRate(speed);');
    final end = source.indexOf('await target.play();', start);
    expect(source.substring(start, end), contains('generation != _openToken'));
  });

  test('手势中结束的媒体只在拖回原页时继续处理', () {
    final start = source.indexOf('void _settlePage()');
    final end = source.indexOf('void _observeFrame()', start);
    final body = source.substring(start, end);
    expect(source, contains('_completedWhilePaging = _openToken;'));
    expect(body, contains('settled != cur'));
    expect(body, contains('else if (completed == _openToken)'));
    expect(body, contains('_completeCurrentMedia()'));
  });

  test('预载交接只执行仍然有效的一轮', () {
    expect(source, contains('_queuedPreloadGen = _preloadGen;'));
    expect(source, contains('if (queued == _preloadGen) unawaited(_runPreloads());'));
  });

  test('只有任务栏与进度条可以横拖，取消不提交', () {
    expect(source, isNot(contains('video-seek-band')));
    expect(source, isNot(contains('_stageSeeking')));
    final controls = File('lib/player_controls.dart').readAsStringSync();
    expect(source, contains('finish: (commit) => _finishProgress(commit: commit)'));
    expect(controls, contains('onHorizontalDragCancel: () => finish(false)'));
    expect(source, contains('pictures: isV ? 0 : pics.length'));
    expect(controls, contains('onHorizontalDragStart: (d)'));
    expect(source, contains('index: drag ?? idx'));
    expect(source, contains('picView(pics[i]'));
    expect(source, contains('child: LockedStageControls('));
    expect(source, contains('onTap: ui ? hideUiNow : showUi'));
    expect(source, contains('stage-lock'));
    expect(source, isNot(contains('_lockedProgressBar')));
    expect(source, contains('if (_locked && ui && !broken)'));
    expect(source, contains('(fs ? 24 : kTaskbarSidePadding * 2)'));
    expect('_scrubStart('.allMatches(source), hasLength(2));
    expect(source, contains('seek: commit && f != null'));
    final stage = source.substring(source.indexOf('Widget _stageGestures('),
        source.indexOf('Future<void> _finishSwipe('));
    expect(stage, isNot(contains('_scrubStart(')));
    expect(source, contains('height: active ? kScrubActiveHeight : kScrubThinHeight'));
    expect(source, contains('if (persistent || _scrubThin || active)'));
    expect(source, contains('ignoring: fs && !ui'));
    expect(controls, contains('onPointerCancel: (_) {\n        finish(false)'));
    expect(controls, contains('onVerticalDragEnd: taskbar'));
    expect(source, contains('await target.seek(position)'));
    expect(source, contains('fs && !ui && !_scrubActive'));
    expect(source, contains('dragging: _draggingProgress'));
    expect(source, contains('canPop: !_locked && !fs'));
    expect(source, contains('absorbing: _locked'));
    expect(source, contains('if (_locked) return KeyEventResult.handled;'));
    final progress = source.substring(source.indexOf('Widget _scrubOverlay()'),
        source.indexOf('Widget _picProgressFlush('));
    expect(progress, contains('bottom: fs && !_locked'));
    expect(progress, isNot(contains('bottom: lift')));

  });

  test('推荐续播从可见列表追加且过期批次不能合并', () {
    final start = source.indexOf('Future<bool> _loadMore(List target)');
    final body = source.substring(start, source.indexOf('Future<void> _collect', start));
    expect(body, contains('_visibleFor(_filter, candidates: page)'));
    expect(body, contains('target.addAll(next.take(_cap))'));
    expect(body, isNot(contains('_fillVisibleToCap')));
    expect(source, contains('works: visible.take(_cap).toList()'));
    expect(source, contains('n is OverscrollNotification'));
    expect(source, contains('if (stillAtEnd()) _moveToPage(base + 1'));
    final check = body.indexOf('generation != batch');
    expect(check, greaterThan(body.indexOf('await _fetchPage')));
    expect(check, lessThan(body.indexOf('target.addAll')));
  });
}
