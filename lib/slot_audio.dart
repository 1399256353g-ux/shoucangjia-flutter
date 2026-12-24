import 'dart:async';

/// 按槽位串行提交原生音频命令。交接静音必须排在已提交的增益之后，
/// 尚未执行的旧增益在真正写入前重新核对所有权。
class SlotAudio {
  Future<void> _tail = Future<void>.value();

  Future<void> submit(Future<void> Function() command) {
    final done = Completer<void>();
    final previous = _tail;
    _tail = done.future;
    return previous.then((_) => command()).whenComplete(done.complete);
  }

  Future<void> volume(double value, Future<void> Function(double) write,
      {required bool Function() ownsAudio}) =>
      submit(() async {
        if (value == 0 || ownsAudio()) await write(value);
      });
}
