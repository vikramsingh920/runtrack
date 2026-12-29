import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:runtrack/tracking/run_tracker.dart';

import 'fakes.dart';

void main() {
  late FakeClock clock;
  late RunTracker run;
  late double north;

  setUp(() {
    clock = FakeClock();
    run = RunTracker(clock: () => clock.now)..autoPause = true;
    north = 0;
  });

  void tick({double? speed, double drift = 0, double accuracy = 5}) {
    clock.advance(1);
    run.add(
      pointAt(
        clock.now,
        north: north + drift,
        speed: speed,
        accuracy: accuracy,
      ),
    );
  }

  /// Moves at [speed], as measured by the chip unless [chip] is false.
  void go(int seconds, {double speed = 3, bool chip = true}) {
    for (var i = 0; i < seconds; i++) {
      north += speed;
      tick(speed: chip ? speed : null);
    }
  }

  void stand(int seconds, {bool chip = true}) {
    for (var i = 0; i < seconds; i++) {
      tick(speed: chip ? 0.1 : null);
    }
  }

  void begin() {
    tick(speed: 0);
    run.start();
  }

  test('a red light stops the clock and setting off starts it', () {
    begin();
    go(60);
    stand(30);
    expect(run.autoPaused, isTrue);
    expect(run.elapsed.inSeconds, inInclusiveRange(64, 67));
    go(60);
    expect(run.state, RunState.running);
    expect(run.elapsed.inSeconds, inInclusiveRange(122, 128));
    expect(run.distanceMeters, closeTo(360, 12));
    expect(run.segments, hasLength(2));
    expect(run.longestGap.inSeconds, lessThan(3));
  });

  test('slow walking is not a stop, with or without a measured speed', () {
    begin();
    go(120, speed: 0.8);
    go(120, speed: 0.8, chip: false);
    expect(run.elapsed.inSeconds, 240);
    expect(run.segments, hasLength(1));
  });

  test('without a measured speed it takes longer', () {
    begin();
    go(30, chip: false);
    stand(10, chip: false);
    expect(run.state, RunState.running);
    stand(10, chip: false);
    expect(run.autoPaused, isTrue);
    go(8, chip: false);
    expect(run.state, RunState.running);
  });

  test('GPS drift while standing still does not restart it', () {
    begin();
    go(30);
    final random = Random(2);
    for (var i = 0; i < 300; i++) {
      tick(
        speed: random.nextDouble() * 0.4,
        drift: random.nextDouble() * 24 - 12,
        accuracy: 8,
      );
    }
    expect(run.autoPaused, isTrue);
    expect(run.elapsed.inSeconds, lessThan(45));
  });

  test('a lost signal never pauses', () {
    begin();
    go(30);
    clock.advance(120); // a tunnel, coming out 300 m further on
    north += 300;
    go(30);
    expect(run.state, RunState.running);
    expect(run.elapsed.inSeconds, 180);
    expect(run.segments, hasLength(1));
  });

  test("the runner's own pause only ends by hand", () {
    begin();
    go(30);
    run.pause();
    expect(run.autoPaused, isFalse);
    go(30);
    expect(run.state, RunState.paused);

    // Pressing pause during an auto-pause makes it their own.
    run.resume();
    go(10);
    stand(10);
    expect(run.autoPaused, isTrue);
    run.pause();
    go(30);
    expect(run.state, RunState.paused);
  });

  test('resuming while still holds until the runner has moved', () {
    begin();
    go(30);
    stand(10);
    run.resume();
    stand(60);
    expect(run.state, RunState.running);
    go(10);
    stand(10);
    expect(run.autoPaused, isTrue);
  });

  test('a run can be finished while auto-paused', () {
    begin();
    go(30);
    stand(10);
    run
      ..pause()
      ..finish();
    expect(run.state, RunState.finished);
    expect(run.autoPaused, isFalse);
  });

  test('a chip stuck at zero does not lose the run', () {
    begin();
    for (var i = 0; i < 200; i++) {
      north += 3;
      tick(speed: 0);
    }
    expect(run.distanceMeters, greaterThan(500));
  });

  test('off, nothing changes', () {
    run.autoPause = false;
    begin();
    go(30);
    stand(60);
    go(30);
    expect(run.elapsed.inSeconds, 120);
    expect(run.segments, hasLength(1));
  });
}
