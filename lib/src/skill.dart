import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import 'job.dart';

/// Something the flock can do, described in one `skill.yaml` file.
///
/// A skill is only data: a prompt, how to split the input and how to check
/// the answers. The format is described in docs/skills.md.
class Skill {
  Skill._({
    required this.name,
    required this.description,
    required this.system,
    required this.prompt,
    required this.split,
    required this.maxWords,
    required this.joinWith,
    required this.finish,
    required this.maxTokens,
    required this.temperature,
    required this.defaults,
    required List<_Check> checks,
  }) : _checks = checks;

  final String name;
  final String description;
  final String system;
  final String prompt;
  final SplitBy split;

  /// The size of one piece when splitting by `words`.
  final int maxWords;
  final String joinWith;

  /// A second prompt that merges the pieces of one document, if any.
  final String? finish;
  final int maxTokens;
  final double temperature;

  /// Parameters and their defaults; a null default means it must be given.
  final Map<String, String?> defaults;
  final List<_Check> _checks;

  static Skill parse(String source) {
    final YamlMap yaml;
    try {
      final Object? loaded = loadYaml(source);
      if (loaded is! YamlMap) {
        throw const FormatException('skill.yaml must contain fields.');
      }
      yaml = loaded;
    } on YamlException catch (e) {
      throw FormatException('skill.yaml is not valid YAML: ${e.message}');
    }
    const known = {
      'name', 'description', 'system', 'prompt', 'split', 'max_words', //
      'join', 'finish', 'max_tokens', 'temperature', 'params', 'checks',
    };
    for (final field in yaml.keys) {
      if (!known.contains(field)) {
        throw FormatException(
          'Unknown field "$field". Known fields: ${known.join(', ')}.',
        );
      }
    }
    T? read<T extends Object>(String field) => switch (yaml[field]) {
      null => null,
      final T value => value,
      final other => throw FormatException(
        '"$field" has the wrong kind of value: $other',
      ),
    };
    String need(String field) =>
        read<String>(field) ??
        (throw FormatException('skill.yaml needs "$field".'));

    final name = need('name');
    if (!RegExp(r'^[a-z][a-z0-9-]*$').hasMatch(name)) {
      throw FormatException(
        '"$name" is not a valid name: use a-z, 0-9 and dashes.',
      );
    }
    final prompt = need('prompt');
    if (!prompt.contains('{{input}}')) {
      throw const FormatException('"prompt" must contain {{input}}.');
    }
    final finish = read<String>('finish');
    if (finish != null && !finish.contains('{{input}}')) {
      throw const FormatException('"finish" must contain {{input}}.');
    }
    final split = read<String>('split') ?? 'none';
    return Skill._(
      name: name,
      description: need('description'),
      system: read<String>('system')?.trim() ?? '',
      prompt: prompt.trim(),
      split:
          SplitBy.values.asNameMap()[split] ??
          (throw FormatException(
            '"split" must be one of ${SplitBy.values.asNameMap().keys.join(', ')}.',
          )),
      maxWords: read<int>('max_words') ?? 600,
      joinWith: read<String>('join') ?? '\n',
      finish: finish?.trim(),
      maxTokens: read<int>('max_tokens') ?? 512,
      temperature: read<num>('temperature')?.toDouble() ?? 0.2,
      defaults: {
        for (final MapEntry(:key, :value)
            in (read<YamlMap>('params') ?? YamlMap()).entries)
          '$key': value == null ? null : '$value',
      },
      checks: [
        for (final check in read<YamlList>('checks') ?? YamlList())
          _Check.parse(check),
      ],
    );
  }

  /// Cuts [input] into jobs whose ids start with [source].
  List<Job> jobsFor(
    String input, {
    required String source,
    Map<String, String> params = const {},
  }) {
    final values = _resolve(params);
    final pieces = splitText(input, split, maxWords: maxWords);
    return [
      for (final (i, piece) in pieces.indexed)
        _job(
          pieces.length == 1 ? source : '$source:${i + 1}',
          prompt,
          piece,
          values,
        ),
    ];
  }

  /// The job that merges the answers for one document, or null if joining
  /// them is enough.
  Job? finishJob(
    List<String> answers, {
    required String source,
    Map<String, String> params = const {},
  }) {
    if (finish == null || answers.length < 2) return null;
    return _job(
      '$source:finish',
      finish!,
      answers.join('\n'),
      _resolve(params),
    );
  }

  Map<String, String> _resolve(Map<String, String> params) {
    for (final name in params.keys) {
      if (!defaults.containsKey(name)) {
        throw FormatException(
          'The skill "${this.name}" has no parameter "$name".',
        );
      }
    }
    return {
      for (final MapEntry(key: name, value: fallback) in defaults.entries)
        name:
            params[name] ??
            fallback ??
            (throw FormatException(
              'The skill "${this.name}" needs --param $name=...',
            )),
    };
  }

  Job _job(
    String id,
    String template,
    String input,
    Map<String, String> values,
  ) {
    // One pass, so text inside the input is never treated as a placeholder.
    String fill(String text, {String? input}) => text.replaceAllMapped(
      RegExp(r'\{\{(\w+)\}\}'),
      (m) => m[1] == 'input' && input != null
          ? input
          : values[m[1]] ??
                (throw FormatException(
                  'The skill "$name" uses {{${m[1]}}} but does not define it.',
                )),
    );
    final checks = [for (final check in _checks) check.fill(fill)];
    return Job(
      id: id,
      system: fill(system),
      prompt: fill(template, input: input),
      maxTokens: maxTokens,
      temperature: temperature,
      check: (answer) => [
        if (answer.trim().isEmpty)
          'the answer is empty'
        else
          for (final check in checks) ?check.problem(answer.trim()),
      ],
    );
  }
}

enum SplitBy { none, lines, paragraphs, words }

/// Cuts [text] into pieces that can be handled on their own.
///
/// `words` keeps paragraphs together where they fit into [maxWords], and
/// otherwise prefers to cut at the end of a sentence.
List<String> splitText(String text, SplitBy by, {int maxWords = 600}) {
  List<String> clean(Iterable<String> parts) => [
    for (final part in parts)
      if (part.trim().isNotEmpty) part.trim(),
  ];
  final paragraphs = clean(text.split(RegExp(r'\r?\n[ \t]*\r?\n')));
  switch (by) {
    case SplitBy.none:
      return clean([text]);
    case SplitBy.lines:
      return clean(const LineSplitter().convert(text));
    case SplitBy.paragraphs:
      return paragraphs;
    case SplitBy.words:
      final space = RegExp(r'\s+');
      int words(String s) => s.split(space).length;
      final parts = <String>[];
      for (final paragraph in paragraphs) {
        if (words(paragraph) <= maxWords) {
          parts.add(paragraph);
          continue;
        }
        // Sentences, and as a last resort plain runs of words.
        for (final sentence in paragraph.split(RegExp(r'(?<=[.!?।。])\s+'))) {
          final list = sentence.split(space);
          for (var i = 0; i < list.length; i += maxWords) {
            parts.add(list.skip(i).take(maxWords).join(' '));
          }
        }
      }
      final pieces = <String>[];
      var current = <String>[];
      var size = 0;
      for (final part in parts) {
        final n = words(part);
        if (size + n > maxWords && current.isNotEmpty) {
          pieces.add(current.join('\n\n'));
          current = [];
          size = 0;
        }
        current.add(part);
        size += n;
      }
      if (current.isNotEmpty) pieces.add(current.join('\n\n'));
      return pieces;
  }
}

/// One rule for an answer, such as `max_words: 60`.
class _Check {
  _Check(this.kind, this.value);

  final String kind;
  final Object? value;

  static const _numbers = {'max_words', 'min_words'};
  static const _texts = {'matches', 'not_matches', 'one_of', 'json_keys'};

  static _Check parse(Object? source) {
    if (source == 'json') return _Check('json', null);
    if (source is YamlMap && source.length == 1) {
      final MapEntry(key: kind, :value) = source.entries.first;
      if (_numbers.contains(kind) && value is int) {
        return _Check(kind as String, value);
      }
      if (_texts.contains(kind) && value is String) {
        return _Check(kind as String, value);
      }
    }
    throw FormatException(
      'Unknown check "$source". Use json, '
      '${[..._numbers, ..._texts].map((k) => '$k: ...').join(', ')}.',
    );
  }

  _Check fill(String Function(String) fill) =>
      value is String ? _Check(kind, fill(value! as String)) : this;

  static List<String> _list(Object? value) => [
    for (final item in (value! as String).split(',')) item.trim(),
  ];

  String? problem(String answer) {
    int words() => answer.split(RegExp(r'\s+')).length;
    switch (kind) {
      case 'max_words':
        final n = words();
        return n > (value! as int) ? '$n words, the limit is $value' : null;
      case 'min_words':
        final n = words();
        return n < (value! as int) ? '$n words, the minimum is $value' : null;
      case 'matches':
        return RegExp(value! as String, dotAll: true).hasMatch(answer)
            ? null
            : 'does not match $value';
      case 'not_matches':
        return RegExp(value! as String, dotAll: true).hasMatch(answer)
            ? 'matches $value'
            : null;
      case 'one_of':
        return _list(value).contains(answer) ? null : 'not one of $value';
      case 'json' || 'json_keys':
        final Object? decoded;
        try {
          decoded = jsonDecode(answer);
        } on FormatException {
          return 'not valid JSON';
        }
        if (kind == 'json') return null;
        if (decoded is! Map<String, Object?>) return 'not a JSON object';
        final keys = decoded.keys.toSet();
        final missing = _list(value).where((k) => !keys.contains(k));
        return missing.isEmpty ? null : 'missing ${missing.join(', ')}';
    }
    throw StateError('Unhandled check $kind');
  }
}

/// Loads skills from folders that each contain a `skill.yaml`.
class SkillLibrary {
  SkillLibrary(this.directories);

  /// Searched in order; the first skill with a name wins.
  final List<Directory> directories;

  /// All skills, sorted by name.
  List<Skill> all() {
    final skills = <String, Skill>{};
    for (final directory in directories) {
      if (!directory.existsSync()) continue;
      for (final folder in directory.listSync().whereType<Directory>()) {
        final file = File(p.join(folder.path, 'skill.yaml'));
        if (!file.existsSync()) continue;
        final Skill skill;
        try {
          skill = Skill.parse(file.readAsStringSync());
        } on FormatException catch (e) {
          throw FormatException('${file.path}: ${e.message}');
        }
        if (skill.name != p.basename(folder.path)) {
          throw FormatException(
            '${file.path}: the folder must be named "${skill.name}".',
          );
        }
        skills.putIfAbsent(skill.name, () => skill);
      }
    }
    return skills.values.toList()..sort((a, b) => a.name.compareTo(b.name));
  }

  Skill find(String name) {
    final skills = all();
    if (skills.isEmpty) {
      throw FormatException(
        'No skills found. Looked in:\n'
        '${directories.map((d) => '  ${d.path}').join('\n')}',
      );
    }
    return skills.where((s) => s.name == name).firstOrNull ??
        (throw FormatException(
          'There is no skill "$name". '
          'Available: ${skills.map((s) => s.name).join(', ')}.',
        ));
  }
}
