import 'dart:async';

import 'package:chumme/core/network/connectivity.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late StreamController<bool> network;
  late List<bool> values;
  late int probes;
  // What the next probes answer; a completer stands for one still in flight.
  late bool internet;
  Completer<bool>? pending;

  // Runs [body] on a fake clock, since the rechecks are timers.
  void testReachability(String description, void Function(FakeAsync async) body) {
    test(description, () {
      fakeAsync((async) {
        network = StreamController<bool>();
        values = [];
        probes = 0;
        internet = true;
        pending = null;
        final sub = internetReachable(
          network.stream,
          probe: () {
            probes++;
            return pending?.future ?? Future.value(internet);
          },
        ).listen(values.add);
        body(async);
        unawaited(sub.cancel());
        async.flushMicrotasks();
        expect(async.pendingTimers, isEmpty);
      });
    });
  }

  testReachability('a network is online only once the probe answers', (async) {
    network.add(true);
    async.flushMicrotasks();
    expect(values, [true]);
    expect(probes, 1);
  });

  testReachability('a network without internet is offline', (async) {
    internet = false;
    network.add(true);
    async.flushMicrotasks();
    expect(values, [false]);
  });

  testReachability('no network is offline without probing', (async) {
    network.add(false);
    async.flushMicrotasks();
    expect(values, [false]);
    expect(probes, 0);
  });

  testReachability('rechecks slowly while reachable, quickly while not', (async) {
    network.add(true);
    async.flushMicrotasks();

    internet = false;
    async.elapse(recheckReachable - const Duration(seconds: 1));
    expect(probes, 1);
    async.elapse(const Duration(seconds: 1));
    expect(probes, 2);
    expect(values, [true, false]);

    // Signing in to the portal shows within the short recheck.
    internet = true;
    async.elapse(recheckUnreachable);
    expect(probes, 3);
    expect(values, [true, false, true]);
  });

  testReachability('repeats nothing while the answer is the same', (async) {
    network.add(true);
    async.flushMicrotasks();
    async.elapse(recheckReachable * 3);
    expect(probes, 4);
    expect(values, [true]);
  });

  testReachability('losing the network stops rechecking', (async) {
    network.add(true);
    async.flushMicrotasks();
    network.add(false);
    async.elapse(recheckReachable * 2);
    expect(probes, 1);
    expect(values, [true, false]);
  });

  testReachability('a probe overtaken by a network change is ignored', (async) {
    pending = Completer<bool>();
    final stale = pending!;
    network.add(true);
    async.flushMicrotasks();
    network.add(false);
    async.flushMicrotasks();
    stale.complete(true);
    async.flushMicrotasks();
    expect(values, [false]);
    // Nor does it schedule a recheck.
    async.elapse(recheckReachable);
    expect(probes, 1);
  });
}
