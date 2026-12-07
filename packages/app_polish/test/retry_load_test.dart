import 'package:app_polish/app_polish.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('1 回目で取れたら読み直さない', () async {
    var calls = 0;
    final r = await loadWithRetry<String>(() async {
      calls++;
      return 'ad';
    });
    expect(r, 'ad');
    expect(calls, 1);
  });

  test('失敗したら待ってから読み直し、delays の数で止める', () {
    fakeAsync((async) {
      var calls = 0;
      String? result = 'unset';
      loadWithRetry<String>(() async {
        calls++;
        return null;
      }).then((r) => result = r);
      async.flushMicrotasks();
      expect(calls, 1);
      async.elapse(const Duration(seconds: 4));
      expect(calls, 1, reason: '5 秒たつまでは読み直さない');
      async.elapse(const Duration(seconds: 1));
      expect(calls, 2);
      async.elapse(const Duration(seconds: 20));
      expect(calls, 3);
      async.elapse(const Duration(minutes: 5));
      expect(calls, 3, reason: '読み直しは 2 回まで');
      expect(result, isNull);
    });
  });

  test('2 回目で取れたらそれを返す', () {
    fakeAsync((async) {
      var calls = 0;
      String? result;
      loadWithRetry<String>(() async => ++calls == 2 ? 'ad' : null)
          .then((r) => result = r);
      async.elapse(const Duration(seconds: 30));
      expect(result, 'ad');
      expect(calls, 2);
    });
  });

  test('shouldStop が true なら読み直さない', () {
    fakeAsync((async) {
      var calls = 0;
      var stop = false;
      loadWithRetry<String>(() async {
        calls++;
        return null;
      }, shouldStop: () => stop);
      async.flushMicrotasks();
      stop = true;
      async.elapse(const Duration(minutes: 1));
      expect(calls, 1);
    });
  });
}
