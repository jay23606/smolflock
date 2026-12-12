/// One small, independent piece of work for one device.
///
/// A job carries its full instructions, so a device needs a model but does
/// not need to have the skill installed.
class Job {
  Job({
    required this.id,
    required this.prompt,
    this.system = '',
    this.maxTokens = 512,
    this.temperature = 0.2,
    this.check,
  });

  final String id;
  final String system;
  final String prompt;
  final int maxTokens;
  final double temperature;

  /// Returns the problems with an answer; an empty list means it passed.
  final List<String> Function(String answer)? check;

  List<String> problemsWith(String answer) => check?.call(answer) ?? const [];
}

/// What a model produced for a job.
class Answer {
  const Answer(this.text, {this.tokens = 0, this.elapsed = Duration.zero});

  final String text;

  /// Tokens the model wrote, or 0 if the engine does not report it.
  final int tokens;
  final Duration elapsed;
}
