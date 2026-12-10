import 'dart:async';

import 'package:kadra_engine/kadra_engine.dart';
import 'package:test/test.dart';

void main() {
  group('NativeEngineGateway (Rust FFI Integration)', () {
    late NativeEngineGateway gateway;

    setUpAll(() async {
      gateway = await NativeEngineGateway.create();
    });

    test('ping() returns pong from Rust core', () async {
      final String result = await gateway.ping();
      expect(result, 'pong');
    });

    test(
      'info() reports rust-core backend and documentCore capability',
      () async {
        final EngineInfo info = await gateway.info();
        expect(info.backend, 'rust-core');
        expect(info.version, '0.1.0');
        expect(info.supports(EngineCapability.documentCore), isTrue);
        expect(info.supports(EngineCapability.hardwareVideoDecode), isFalse);
      },
    );

    test(
      'runSyntheticJob streams progress and completes with JobSucceeded',
      () async {
        final CancellableJob<int> job = gateway.runSyntheticJob(
          steps: 4,
          stepDuration: const Duration(milliseconds: 5),
        );

        final List<double?> progressFractions = <double?>[];
        final List<String?> progressMessages = <String?>[];

        job.progress.listen((JobProgress p) {
          progressFractions.add(p.fraction);
          progressMessages.add(p.message);
        });

        final JobOutcome<int> outcome = await job.outcome;

        expect(outcome, isA<JobSucceeded<int>>());
        expect((outcome as JobSucceeded<int>).value, 4);

        // Verify progress fractions and messages
        expect(progressFractions, hasLength(4));
        expect(progressFractions[0], closeTo(0.25, 0.001));
        expect(progressFractions[1], closeTo(0.50, 0.001));
        expect(progressFractions[2], closeTo(0.75, 0.001));
        expect(progressFractions[3], closeTo(1.00, 0.001));
        expect(progressMessages[3], 'Step 4/4');
      },
    );

    test(
      'runSyntheticJob cooperative cancellation stops Rust execution mid-task',
      () async {
        final CancellableJob<int> job = gateway.runSyntheticJob(
          steps: 50,
          stepDuration: const Duration(milliseconds: 15),
        );

        final List<double?> receivedFractions = <double?>[];
        job.progress.listen((JobProgress p) {
          receivedFractions.add(p.fraction);
        });

        // Allow 2-3 steps to run
        await Future<void>.delayed(const Duration(milliseconds: 40));
        expect(job.isCancelled, isFalse);

        job.cancel();
        expect(job.isCancelled, isTrue);

        final JobOutcome<int> outcome = await job.outcome;
        expect(outcome, isA<JobCancelled<int>>());

        // Task must have stopped well before reaching 50 steps
        expect(receivedFractions.length, lessThan(30));

        // Repeated cancellation is safe and has no adverse effect
        job.cancel();
        expect(job.isCancelled, isTrue);
      },
    );

    test(
      'cancellation before task start returns JobCancelled immediately',
      () async {
        final CancellableJob<int> job = gateway.runSyntheticJob(
          steps: 20,
          stepDuration: const Duration(milliseconds: 10),
        );
        job.cancel();

        final JobOutcome<int> outcome = await job.outcome;
        expect(outcome, isA<JobCancelled<int>>());
        expect(job.isCancelled, isTrue);
      },
    );

    test(
      'job failure reports JobFailed without throwing or crashing isolate',
      () async {
        final CancellableJob<int> job = gateway.runSyntheticJob(
          steps: 5,
          stepDuration: const Duration(milliseconds: 5),
          failAtStep: 2,
        );

        final List<double?> fractions = <double?>[];
        job.progress.listen((JobProgress p) {
          fractions.add(p.fraction);
        });

        final JobOutcome<int> outcome = await job.outcome;
        expect(outcome, isA<JobFailed<int>>());

        final JobFailed<int> failed = outcome as JobFailed<int>;
        expect(failed.error, isA<StateError>());
        expect(
          (failed.error as StateError).message,
          contains('simulated failure at step 2'),
        );
        // Completed steps before failure
        expect(fractions.length, 2);
      },
    );

    test(
      'parallel independent jobs run concurrently without interference',
      () async {
        final CancellableJob<int> jobA = gateway.runSyntheticJob(
          steps: 5,
          stepDuration: const Duration(milliseconds: 5),
        );
        final CancellableJob<int> jobB = gateway.runSyntheticJob(
          steps: 50,
          stepDuration: const Duration(milliseconds: 20),
        );
        final CancellableJob<int> jobC = gateway.runSyntheticJob(
          steps: 4,
          stepDuration: const Duration(milliseconds: 5),
        );

        // Cancel only jobB
        jobB.cancel();

        final List<JobOutcome<int>> outcomes = await Future.wait(
          <Future<JobOutcome<int>>>[jobA.outcome, jobB.outcome, jobC.outcome],
        );

        expect(outcomes[0], isA<JobSucceeded<int>>());
        expect((outcomes[0] as JobSucceeded<int>).value, 5);

        expect(outcomes[1], isA<JobCancelled<int>>());

        expect(outcomes[2], isA<JobSucceeded<int>>());
        expect((outcomes[2] as JobSucceeded<int>).value, 4);
      },
    );

    test('simulateWork alias behaves identically to runSyntheticJob', () async {
      final CancellableJob<int> job = gateway.simulateWork(
        steps: 3,
        stepDuration: const Duration(milliseconds: 2),
      );
      final JobOutcome<int> outcome = await job.outcome;
      expect(outcome, isA<JobSucceeded<int>>());
      expect((outcome as JobSucceeded<int>).value, 3);
    });

    test(
      'gateway dispose prevents subsequent operations with StateError',
      () async {
        final NativeEngineGateway tempGateway =
            await NativeEngineGateway.create();
        await tempGateway.dispose();

        expect(tempGateway.ping, throwsStateError);
        expect(tempGateway.info, throwsStateError);
        expect(tempGateway.runSyntheticJob, throwsStateError);
        expect(tempGateway.simulateWork, throwsStateError);
      },
    );
  });
}
