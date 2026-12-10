import 'dart:async';

import 'package:meta/meta.dart';

/// Thrown by [CancellationToken.throwIfCancelled].
final class JobCancelledException implements Exception {
  const JobCancelledException();

  @override
  String toString() => 'JobCancelledException';
}

/// Cooperative cancellation flag shared between the caller and the job.
/// Mirrors the Rust-side token (ARCHITECTURE.md §7.3).
final class CancellationToken {
  final Completer<void> _completer = Completer<void>();

  bool get isCancelled => _completer.isCompleted;

  /// Completes when [cancel] is called.
  Future<void> get whenCancelled => _completer.future;

  void cancel() {
    if (!_completer.isCompleted) _completer.complete();
  }

  void throwIfCancelled() {
    if (isCancelled) throw const JobCancelledException();
  }
}

@immutable
final class JobProgress {
  const JobProgress(this.fraction, {this.message});

  /// 0.0 – 1.0, or `null` when indeterminate.
  final double? fraction;
  final String? message;
}

/// Final result of a job.
sealed class JobOutcome<T> {
  const JobOutcome();
}

final class JobSucceeded<T> extends JobOutcome<T> {
  const JobSucceeded(this.value);
  final T value;
}

final class JobCancelled<T> extends JobOutcome<T> {
  const JobCancelled();
}

final class JobFailed<T> extends JobOutcome<T> {
  const JobFailed(this.error, this.stackTrace);
  final Object error;
  final StackTrace stackTrace;
}

typedef JobBody<T> = Future<T> Function(
  CancellationToken token,
  void Function(JobProgress progress) report,
);

/// Handle to a background job: progress stream, outcome, cancellation.
///
/// The outcome future never throws; failures are reported as [JobFailed].
final class CancellableJob<T> {
  CancellableJob._(this.id, this._token, this._progress, this.outcome);

  /// Runs [body] and wraps it into a job handle.
  factory CancellableJob.run(String id, JobBody<T> body) {
    final CancellationToken token = CancellationToken();
    final StreamController<JobProgress> progress =
        StreamController<JobProgress>.broadcast(sync: false);

    Future<JobOutcome<T>> execute() async {
      try {
        final T value = await body(token, (JobProgress p) {
          if (!progress.isClosed && !token.isCancelled) progress.add(p);
        });
        if (token.isCancelled) return JobCancelled<T>();
        return JobSucceeded<T>(value);
      } on JobCancelledException {
        return JobCancelled<T>();
      } catch (e, st) {
        if (token.isCancelled) return JobCancelled<T>();
        return JobFailed<T>(e, st);
      } finally {
        await progress.close();
      }
    }

    return CancellableJob<T>._(id, token, progress, execute());
  }

  final String id;
  final CancellationToken _token;
  final StreamController<JobProgress> _progress;
  final Future<JobOutcome<T>> outcome;

  Stream<JobProgress> get progress => _progress.stream;
  bool get isCancelled => _token.isCancelled;

  /// Requests cancellation. The job stops at its next checkpoint.
  void cancel() => _token.cancel();
}
