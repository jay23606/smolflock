import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

/// A model the app can download.
///
/// The address names an exact revision and the file is checked against
/// [sha256], so what runs is what was tested.
class PhoneModel {
  const PhoneModel({
    required this.id,
    required this.name,
    required this.advice,
    required this.bytes,
    required this.sha256,
    required this.url,
    required this.license,
  });

  final String id;
  final String name;

  /// Which devices it suits.
  final String advice;
  final int bytes;
  final String sha256;
  final String url;
  final String license;

  String get size => bytes >= 1000000000
      ? '${(bytes / 1e9).toStringAsFixed(1)} GB'
      : '${(bytes / 1e6).round()} MB';
}

const phoneModels = [
  PhoneModel(
    id: 'qwen3.5-0.8b',
    name: 'Qwen3.5 0.8B',
    advice: 'Quick, for simple work. Too small for a good chat.',
    bytes: 532517120,
    sha256: 'bd258782e35f7f458f8aced1adc053e6e92e89bc735ba3be89d38a06121dc517',
    url: 'https://huggingface.co/unsloth/Qwen3.5-0.8B-GGUF/resolve/6ab461498e2023f6e3c1baea90a8f0fe38ab64d0/Qwen3.5-0.8B-Q4_K_M.gguf',
    license: 'Apache 2.0',
  ),
  PhoneModel(
    id: 'qwen3.5-2b',
    name: 'Qwen3.5 2B',
    advice: 'A good start for chatting. For 6 GB of memory or more.',
    bytes: 1280835840,
    sha256: 'aaf42c8b7c3cab2bf3d69c355048d4a0ee9973d48f16c731c0520ee914699223',
    url: 'https://huggingface.co/unsloth/Qwen3.5-2B-GGUF/resolve/f6d5376be1edb4d416d56da11e5397a961aca8ae/Qwen3.5-2B-Q4_K_M.gguf',
    license: 'Apache 2.0',
  ),
  PhoneModel(
    id: 'gemma-4-e2b',
    name: 'Gemma 4 E2B',
    advice: 'The most capable here. For 12 GB of memory or more.',
    bytes: 3106738272,
    sha256: '740185b21d22ceb83a11c3aa62ad5842ef32c70f6096d756bbee85a1e4ec34b8',
    url: 'https://huggingface.co/unsloth/gemma-4-E2B-it-GGUF/resolve/0314792d7f1f7e229411f620751375812bb9faf2/gemma-4-E2B-it-Q4_K_M.gguf',
    license: 'Apache 2.0',
  ),
];

/// A download that stopped, with a message for the user.
class DownloadException implements Exception {
  DownloadException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Keeps model files on this device.
class ModelStore {
  ModelStore(this.folder);

  final Directory folder;

  File file(PhoneModel model) => File(p.join(folder.path, '${model.id}.gguf'));
  File _part(PhoneModel model) => File('${file(model).path}.part');

  bool has(PhoneModel model) => file(model).existsSync();

  Future<void> delete(PhoneModel model) async {
    for (final f in [file(model), _part(model)]) {
      if (f.existsSync()) await f.delete();
    }
  }

  /// Downloads [model] and yields progress from 0 to 1. Cancelling the
  /// subscription pauses: the next call continues where this one stopped.
  Stream<double> download(PhoneModel model) async* {
    await folder.create(recursive: true);
    final part = _part(model);
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    IOSink? sink;
    try {
      var have = part.existsSync() ? part.lengthSync() : 0;
      if (have > model.bytes) {
        await part.delete();
        have = 0;
      }
      if (have < model.bytes) {
        final request = await client.getUrl(Uri.parse(model.url));
        if (have > 0) {
          request.headers.set(HttpHeaders.rangeHeader, 'bytes=$have-');
        }
        final response = await request.close();
        switch (response.statusCode) {
          case HttpStatus.partialContent:
            break;
          case HttpStatus.ok:
            have = 0; // The server ignored the range: start again.
          default:
            throw DownloadException(
              'The download server answered ${response.statusCode}. '
              'Please try again later.',
            );
        }
        sink = part.openWrite(
          mode: have == 0 ? FileMode.write : FileMode.append,
        );
        var shown = 0.0;
        await for (final data in response.timeout(
          const Duration(seconds: 30),
        )) {
          sink.add(data);
          have += data.length;
          if (have > model.bytes) break;
          final progress = have / model.bytes;
          if (progress - shown >= 0.002) {
            // Also keeps a fast network from outrunning slow storage.
            await sink.flush();
            yield shown = progress;
          }
        }
        await sink.close();
        sink = null;
        if (have < model.bytes) {
          throw DownloadException(
            'The connection was lost. Tap to continue the download.',
          );
        }
      }
      final digest = await sha256.bind(part.openRead()).first;
      if ('$digest' != model.sha256) {
        await part.delete();
        throw DownloadException(
          'The file was damaged on the way and has been removed. '
          'Please download it again.',
        );
      }
      await part.rename(file(model).path);
      yield 1;
    } on TimeoutException {
      throw DownloadException(
        'The connection is too slow or was lost. Tap to continue.',
      );
    } on FileSystemException catch (e) {
      throw DownloadException(
        e.osError?.errorCode == 28
            ? 'There is not enough free space for this model.'
            : 'The model could not be saved: ${e.message}',
      );
    } on IOException {
      throw DownloadException(
        'No connection to the download server. Tap to continue.',
      );
    } finally {
      await sink?.close();
      client.close(force: true);
    }
  }
}
