import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:runtrack/tracking/run_tracker.dart';

import 'fakes.dart';

void main() {
  late FakeClock clock;
  late RunTracker run;

  setUp(() {
    clock = FakeClock();
    run = RunTracker(clock: () => clock.now);
  });

  /// One second passes and a GPS point arrives.
  void tick({double north = 0, double east = 0, double accuracy = 5}) {
    clock.advance(1);
    run.add(pointAt(clock.now, north: north, east: east, accuracy: accuracy));
  }

  /// Runs north at [speed] m/s for [seconds], starting at [from] metres.
  double jog(int seconds, {double from = 0, double speed = 3}) {
    for (var i = 1; i <= seconds; i++) {
      tick(north: from + speed * i);
    }
    return from + speed * seconds;
  }

  void startAtOrigin() {
    tick();
    run.start();
  }

  test('a straight 999 m run is within 1%', () {
    startAtOrigin();
    jog(333);
    expect(run.distanceMeters, closeTo(999, 10));
    expect(run.elapsed, const Duration(seconds: 333));
    expect(run.currentPace, closeTo(1000 / 3, 2));
    expect(run.averagePace, closeTo(1000 / 3, 4));
  });

  test('GPS wobble while standing still adds nothing', () {
    startAtOrigin();
    final random = Random(1);
    for (var i = 0; i < 120; i++) {
      tick(
        north: random.nextDouble() * 6 - 3,
        east: random.nextDouble() * 6 - 3,
        accuracy: 10,
      );
    }
    expect(run.distanceMeters, 0);
    expect(run.currentPace, isNull);
  });

  test('inaccurate points are ignored', () {
    startAtOrigin();
    tick(north: 80, accuracy: 60);
    expect(run.distanceMeters, 0);
    expect(run.lastAccuracy, 60);
  });

  test('one bad jump is ignored', () {
    startAtOrigin();
    var north = jog(30);
    tick(north: north, east: 400);
    north = jog(30, from: north);
    expect(run.distanceMeters, closeTo(180, 8));
    expect(run.segments, hasLength(1));
  });

  test('a real change of place is believed, without counting the jump', () {
    startAtOrigin();
    jog(10);
    jog(20, from: 1000);
    expect(run.segments, hasLength(2));
    expect(run.distanceMeters, closeTo(30 + 54, 10));
  });

  test('a lost signal counts the gap as a straight line', () {
    startAtOrigin();
    jog(10);
    clock.advance(60);
    tick(north: 213);
    expect(run.distanceMeters, closeTo(213, 6));
  });

  test('movement while paused is not counted', () {
    startAtOrigin();
    final north = jog(20);
    run.pause();
    final paused = run.distanceMeters;
    jog(20, from: north);
    expect(run.distanceMeters, paused);
    expect(run.elapsed, const Duration(seconds: 20));

    run.resume();
    jog(20, from: north + 60);
    expect(run.distanceMeters, closeTo(paused + 60, 6));
    expect(run.elapsed, const Duration(seconds: 40));
    expect(run.segments, hasLength(2));
  });

  test('out of order and late points are ignored', () {
    startAtOrigin();
    jog(10);
    final distance = run.distanceMeters;
    run.add(pointAt(clock.now.subtract(const Duration(seconds: 5)), north: 60));
    clock.advance(60);
    run.add(
      pointAt(clock.now.subtract(const Duration(seconds: 30)), north: 90),
    );
    expect(run.distanceMeters, distance);
  });

  test('a phone clock that differs from GPS time still tracks', () {
    void skewed(double north) {
      clock.advance(1);
      run.add(
        pointAt(clock.now.subtract(const Duration(hours: 1)), north: north),
      );
    }

    skewed(0);
    run.start();
    for (var i = 1; i <= 20; i++) {
      skewed(i * 3);
    }
    expect(run.distanceMeters, closeTo(60, 6));
  });

  /// Like [tick], with a speed measured by the GPS chip.
  void tickAt(double north, double speed) {
    clock.advance(1);
    run.add(pointAt(clock.now, north: north, speed: speed, accuracy: 20));
  }

  test('measured speed shows pace within a second, even on a weak signal', () {
    tickAt(0, 0);
    run.start();
    tickAt(3, 3);
    expect(run.currentPace, closeTo(1000 / 3, 1));
  });

  test('measured pace follows a change of speed within 3 seconds', () {
    tickAt(0, 0);
    run.start();
    for (var i = 1; i <= 10; i++) {
      tickAt(i * 2, 2);
    }
    for (var i = 1; i <= 3; i++) {
      tickAt(20 + i * 4, 4);
    }
    expect(run.currentPace, closeTo(250, 1));
  });

  test('measured pace clears within 3 seconds of stopping', () {
    tickAt(0, 0);
    run.start();
    for (var i = 1; i <= 10; i++) {
      tickAt(i * 3, 3);
    }
    for (var i = 0; i < 3; i++) {
      tickAt(30, 0.1);
    }
    expect(run.currentPace, isNull);
  });

  test('measured pace clears when the signal is lost', () {
    tickAt(0, 0);
    run.start();
    tickAt(3, 3);
    clock.advance(10);
    expect(run.currentPace, isNull);
  });

  test('current pace clears after stopping', () {
    startAtOrigin();
    final north = jog(30);
    expect(run.currentPace, isNotNull);
    for (var i = 0; i < 15; i++) {
      tick(north: north);
    }
    expect(run.currentPace, isNull);
  });

  test('longest gap counts lost signal but not pauses', () {
    startAtOrigin();
    final north = jog(10);
    expect(run.longestGap, const Duration(seconds: 1));
    run.pause();
    clock.advance(300);
    run.resume();
    jog(5, from: north);
    expect(run.longestGap, const Duration(seconds: 1));
    clock.advance(40);
    tick(north: north + 100);
    expect(run.longestGap, const Duration(seconds: 41));
  });

  test('a gap still open at pause is counted', () {
    startAtOrigin();
    jog(5);
    clock.advance(30);
    run.pause();
    expect(run.longestGap, const Duration(seconds: 30));
  });

  test('finish only works from pause and freezes the run', () {
    startAtOrigin();
    jog(10);
    run.finish();
    expect(run.state, RunState.running);
    run.pause();
    run.finish();
    final distance = run.distanceMeters;
    jog(10, from: 30);
    expect(run.state, RunState.finished);
    expect(run.distanceMeters, distance);
    expect(run.elapsed, const Duration(seconds: 10));
  });
}
