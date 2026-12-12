import 'engine.dart';
import 'job.dart';
import 'scheduler.dart';
import 'skill.dart';

/// The finished work for one input.
class DocumentResult {
  DocumentResult({
    required this.source,
    required this.text,
    required this.outcome,
    required this.problems,
  });

  /// The name of the input, such as a file name.
  final String source;
  final String text;

  /// The worst outcome of all its jobs.
  final Outcome outcome;

  /// What went wrong, by job.
  final Map<String, List<String>> problems;
}

/// The results of one skill, in the order of the inputs.
class SkillReport {
  SkillReport(this.documents, this.runs);

  final List<DocumentResult> documents;

  /// One for the pieces, and a second one if the skill merges them.
  final List<RunReport> runs;
}

/// Runs [skill] on each of the [inputs], given by name: splits them, shares the
/// pieces, and joins or merges the answers.
///
/// Throws [FormatException] if a parameter is missing or unknown.
Future<SkillReport> runSkill({
  required Skill skill,
  required Map<String, String> inputs,
  required Scheduler scheduler,
  Map<String, String> params = const {},
  void Function(RunEvent event)? onEvent,
  CancelToken? cancel,
}) async {
  final pieces = {
    for (final MapEntry(key: source, value: text) in inputs.entries)
      source: skill.jobsFor(text, source: source, params: params),
  };
  final results = <Job, JobResult>{};
  final runs = <RunReport>[];
  Future<void> run(Iterable<Job> jobs) async {
    final report = await scheduler.run(
      [...jobs],
      onEvent: onEvent,
      cancel: cancel,
    );
    runs.add(report);
    for (final result in report.results) {
      results[result.job] = result;
    }
  }

  await run(pieces.values.expand((jobs) => jobs));
  final merging = <String, Job>{};
  for (final MapEntry(key: source, value: jobs) in pieces.entries) {
    final answers = [for (final job in jobs) results[job]!.answer?.text];
    // With a piece missing, a merged text would hide the gap.
    if (answers.contains(null)) continue;
    final job = skill.finishJob(
      answers.nonNulls.toList(),
      source: source,
      params: params,
    );
    if (job != null) merging[source] = job;
  }
  if (merging.isNotEmpty) await run(merging.values);

  return SkillReport([
    for (final MapEntry(key: source, value: jobs) in pieces.entries)
      _document(source, skill, [
        for (final job in jobs) results[job]!,
      ], results[merging[source]]),
  ], runs);
}

DocumentResult _document(
  String source,
  Skill skill,
  List<JobResult> pieces,
  JobResult? merged,
) {
  final all = [...pieces, ?merged];
  return DocumentResult(
    source: source,
    text:
        merged?.answer?.text ??
        pieces.map((r) => r.answer?.text ?? '').join(skill.joinWith),
    outcome: all.fold(
      Outcome.passed,
      (worst, r) => r.outcome.index > worst.index ? r.outcome : worst,
    ),
    problems: {
      for (final r in all)
        if (r.outcome != Outcome.passed) r.job.id: r.problems,
    },
  );
}
