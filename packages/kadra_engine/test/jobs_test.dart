import 'package:kadra_engine/kadra_engine.dart';
import 'package:test/test.dart';

void main() {
  group('FakeEngineGateway', () {
    test('reports fake backend without capabilities', () async {
      final FakeEngineGateway engine = FakeEngineGateway();
      final EngineInfo info = await engine.info();
      expect(info.backend, 'fake');
      expect(info.supports(EngineCapability.documentCore), isFalse);
      await engine.dispose();
      expect(engine.info, throwsStateError);
    });
  });

  group('WebEngineGateway', () {
    test('reports web-adapter and only web-supported capabilities', () async {
      final WebEngineGateway engine = WebEngineGateway();
      expect(await engine.ping(), 'pong-web');
      final EngineInfo info = await engine.info();
      expect(info.backend, 'web-adapter');
      expect(info.supports(EngineCapability.webCodecsMedia), isTrue);
      // Native FFMpeg or Native hardware decode must NOT be claimed as supported
      expect(info.supports(EngineCapability.ffmpegMedia), isFalse);
      expect(info.supports(EngineCapability.hardwareVideoDecode), isFalse);
      await engine.dispose();
      expect(engine.info, throwsStateError);
      expect(engine.ping, throwsStateError);
    });

    test('runSyntheticJob on Web completes with progress', () async {
      final WebEngineGateway engine = WebEngineGateway();
      final CancellableJob<int> job = engine.runSyntheticJob(
        steps: 3,
        stepDuration: Duration.zero,
      );
      final List<double?> fractions = <double?>[];
      job.progress.listen((JobProgress p) => fractions.add(p.fraction));

      final JobOutcome<int> outcome = await job.outcome;
      expect(outcome, isA<JobSucceeded<int>>());
      expect((outcome as JobSucceeded<int>).value, 3);
      await Future<void>.delayed(Duration.zero);
      expect(fractions.length, 3);
      expect(fractions.last, 1.0);
    });

    test('runSyntheticJob on Web can be cancelled', () async {
      final WebEngineGateway engine = WebEngineGateway();
      final CancellableJob<int> job = engine.runSyntheticJob(
        steps: 100,
        stepDuration: const Duration(milliseconds: 5),
      );
      await Future<void>.delayed(const Duration(milliseconds: 15));
      job.cancel();

      final JobOutcome<int> outcome = await job.outcome;
      expect(outcome, isA<JobCancelled<int>>());
      expect(job.isCancelled, isTrue);
    });

    test('runSyntheticJob on Web handles failure gracefully', () async {
      final WebEngineGateway engine = WebEngineGateway();
      final CancellableJob<int> job = engine.runSyntheticJob(
        steps: 4,
        stepDuration: Duration.zero,
        failAtStep: 1,
      );
      final JobOutcome<int> outcome = await job.outcome;
      expect(outcome, isA<JobFailed<int>>());
      expect((outcome as JobFailed<int>).error, isA<StateError>());
    });
  });

  group('CancellableJob', () {
    test('completes with progress', () async {
      final CancellableJob<int> job = FakeEngineGateway().simulateWork(
        steps: 4,
        stepDuration: Duration.zero,
      );
      final List<double?> fractions = <double?>[];
      job.progress.listen((JobProgress p) => fractions.add(p.fraction));
      final JobOutcome<int> outcome = await job.outcome;
      expect(outcome, isA<JobSucceeded<int>>());
      expect((outcome as JobSucceeded<int>).value, 4);
      await Future<void>.delayed(Duration.zero);
      expect(fractions.last, 1.0);
    });

    test('cancel yields JobCancelled', () async {
      final CancellableJob<int> job = FakeEngineGateway().simulateWork(
        steps: 1000,
        stepDuration: const Duration(milliseconds: 1),
      );
      await Future<void>.delayed(const Duration(milliseconds: 5));
      job.cancel();
      expect(await job.outcome, isA<JobCancelled<int>>());
      expect(job.isCancelled, isTrue);
    });

    test('errors are reported as JobFailed, not thrown', () async {
      final CancellableJob<int> job = FakeEngineGateway().simulateWork(
        steps: 3,
        stepDuration: Duration.zero,
        failAtStep: 1,
      );
      final JobOutcome<int> outcome = await job.outcome;
      expect(outcome, isA<JobFailed<int>>());
      expect((outcome as JobFailed<int>).error, isA<StateError>());
    });
  });
}
