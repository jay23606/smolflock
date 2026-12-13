import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:smolflock/smolflock.dart';

import 'settings.dart';

/// One message as it is shown and kept.
class ChatTurn {
  ChatTurn(
    this.role,
    this.text, {
    this.device,
    this.problem,
    this.search,
    this.sources = const [],
  });

  final ChatRole role;
  String text;

  /// Who wrote the answer.
  String? device;

  /// Why there is no complete answer.
  String? problem;

  /// What was searched for on the web, and what was found.
  String? search;
  List<({String title, String url})> sources;

  Map<String, Object?> toJson() => {
    'role': role.name,
    'text': text,
    'device': ?device,
    'problem': ?problem,
    'search': ?search,
    if (sources.isNotEmpty)
      'sources': [
        for (final s in sources) {'title': s.title, 'url': s.url},
      ],
  };

  static ChatTurn fromJson(Object? json) {
    final message = ChatMessage.fromJson(json);
    final map = json! as Map<String, Object?>;
    return ChatTurn(
      message.role,
      message.text,
      device: map['device'] as String?,
      problem: map['problem'] as String?,
      search: map['search'] as String?,
      sources: [
        if (map['sources'] case final List<Object?> sources)
          for (final source in sources)
            if (source case {
              'title': final String title,
              'url': final String url,
            })
              (title: title, url: url),
      ],
    );
  }
}

class Conversation {
  Conversation({required this.id, required this.updated, List<ChatTurn>? turns})
    : turns = turns ?? [];

  final String id;
  DateTime updated;
  final List<ChatTurn> turns;

  String get title {
    final first = turns
        .where((t) => t.role == ChatRole.user)
        .firstOrNull
        ?.text
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ');
    return first == null || first.isEmpty ? 'New chat' : first;
  }
}

/// Keeps conversations on this device, one file each, and nowhere else.
class ChatStore {
  ChatStore(this.folder);

  final Directory folder;

  File _file(String id) => File(p.join(folder.path, '$id.json'));

  /// All conversations, the latest first. A damaged one is left out.
  List<Conversation> load() {
    if (!folder.existsSync()) return [];
    final all = <Conversation>[];
    for (final file in folder.listSync().whereType<File>()) {
      if (p.extension(file.path) != '.json') continue;
      try {
        if (jsonDecode(file.readAsStringSync()) case {
          'updated': final String updated,
          'turns': final List<Object?> turns,
        }) {
          all.add(
            Conversation(
              id: p.basenameWithoutExtension(file.path),
              updated: DateTime.parse(updated),
              turns: [for (final turn in turns) ChatTurn.fromJson(turn)],
            ),
          );
        }
      } on FormatException {
        // Damaged.
      } on FileSystemException {
        // Not readable.
      }
    }
    return all..sort((a, b) => b.updated.compareTo(a.updated));
  }

  void save(Conversation chat) {
    folder.createSync(recursive: true);
    // Renaming is atomic, so a crash cannot leave half a file.
    File('${_file(chat.id).path}.new')
      ..writeAsStringSync(
        jsonEncode({
          'updated': chat.updated.toIso8601String(),
          'turns': [for (final turn in chat.turns) turn.toJson()],
        }),
        flush: true,
      )
      ..renameSync(_file(chat.id).path);
  }

  void delete(String id) {
    final file = _file(id);
    if (file.existsSync()) file.deleteSync();
  }
}

/// The conversations and the answer that is being written.
class FlockChat extends ChangeNotifier {
  FlockChat({
    required this.store,
    required this.settings,
    required this.partners,
    Wikipedia? wikipedia,
  }) : history = store.load(),
       _wikipedia = wikipedia ?? Wikipedia();

  final ChatStore store;
  final Settings settings;

  /// Who can answer right now, the strongest first.
  final List<Worker> Function() partners;

  final Wikipedia _wikipedia;
  final List<Conversation> history;
  Conversation _current = _newChat();
  StreamSubscription<ChatEvent>? _writing;
  Completer<void>? _answered;
  Completer<bool>? _permission;

  /// What the model wants to search for, while it waits for the permission.
  String? get wantsToSearch => _wantsToSearch;
  String? _wantsToSearch;

  /// Whether a device here has a model that can decide when to search.
  bool get canSearch => partners().any(canDecide);

  Conversation get current => _current;
  bool get isWriting => _writing != null;

  static Conversation _newChat() {
    final now = DateTime.now();
    return Conversation(id: '${now.microsecondsSinceEpoch}', updated: now);
  }

  /// The order in which devices are asked: the one the user chose, if it is
  /// here, and then the others in case it leaves.
  List<Worker> get order {
    final all = partners();
    final chosen = settings.chatDevice;
    return [
      for (final w in all)
        if (w.name == chosen) w,
      for (final w in all)
        if (w.name != chosen) w,
    ];
  }

  void choose(String? device) {
    settings.chatDevice = device;
    notifyListeners();
  }

  /// Answers the question whether the chat may use the web, or changes it later.
  void allowWeb(bool value) {
    settings.webSearch = value;
    final permission = _permission;
    _permission = null;
    _wantsToSearch = null;
    permission?.complete(value);
    notifyListeners();
  }

  Future<bool> _mayISearch(String query) {
    if (settings.webSearch case final decided?) return Future.value(decided);
    _wantsToSearch = query;
    notifyListeners();
    return (_permission = Completer()).future;
  }

  void startNew() {
    stop();
    _current = _newChat();
    notifyListeners();
  }

  void open(Conversation chat) {
    stop();
    _current = chat;
    notifyListeners();
  }

  void delete(Conversation chat) {
    if (chat == _current) startNew();
    history.remove(chat);
    store.delete(chat.id);
    notifyListeners();
  }

  /// Asks [text] and completes when the answer is finished or stopped.
  Future<void> send(String text) async {
    if (isWriting || text.trim().isEmpty) return;
    _current.turns.add(ChatTurn(ChatRole.user, text.trim()));
    await _answer();
  }

  /// Asks the last question again.
  Future<void> retry() async {
    if (isWriting) return;
    while (_current.turns.lastOrNull?.role == ChatRole.assistant) {
      _current.turns.removeLast();
    }
    if (_current.turns.isNotEmpty) await _answer();
  }

  /// Stops the device and keeps what it has written.
  void stop() {
    final writing = _writing;
    if (writing == null) return;
    unawaited(writing.cancel());
    _finish();
  }

  Future<void> _answer() {
    final chat = _current;
    final messages = [
      for (final turn in chat.turns)
        if (turn.text.isNotEmpty) ChatMessage(turn.role, turn.text),
    ];
    final events = settings.webSearch == false
        ? askFlock(
            ChatRequest([
              // The time is new for every question.
              ChatMessage(ChatRole.system, chatInstructions()),
              ...messages,
            ]),
            order,
          )
        : askWithWeb(messages, order, _wikipedia, allow: _mayISearch);
    final turn = ChatTurn(ChatRole.assistant, '');
    chat.turns.add(turn);
    _save(chat);
    final answered = _answered = Completer<void>();
    _writing = events.listen(
      (event) {
        switch (event) {
          case ChatStarted(:final worker):
            turn
              ..device = worker.name
              ..text = '';
          case ChatText(:final text):
            turn.text += text;
          case ChatSearching(:final query):
            turn.search = query;
          case ChatSources(:final sources):
            turn.sources = [
              for (final s in sources) (title: s.title, url: '${s.url}'),
            ];
        }
        notifyListeners();
      },
      onError: (Object e) {
        turn.problem = '$e';
        _finish();
      },
      onDone: _finish,
      cancelOnError: true,
    );
    notifyListeners();
    return answered.future;
  }

  void _finish() {
    if (_writing == null) return;
    _writing = null;
    _wantsToSearch = null;
    // Without an answer nothing is sent.
    _permission?.complete(false);
    _permission = null;
    final last = _current.turns.lastOrNull;
    if (last != null && last.role == ChatRole.assistant) {
      last.text = last.text.trim();
      if (last.text.isEmpty) last.problem ??= 'Stopped.';
    }
    _save(_current);
    _answered?.complete();
    _answered = null;
    notifyListeners();
  }

  void _save(Conversation chat) {
    chat.updated = DateTime.now();
    history
      ..remove(chat)
      ..insert(0, chat);
    store.save(chat);
  }

  @override
  void dispose() {
    unawaited(_writing?.cancel());
    super.dispose();
  }
}
