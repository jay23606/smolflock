import 'dart:async';
import 'dart:io';

import 'package:llamadart/llamadart.dart';
import 'package:smolflock/smolflock.dart';

/// Runs a model inside the app with llama.cpp.
class PhoneEngine implements DisposableEngine {
  PhoneEngine._(this._llama, this.name);

  final LlamaEngine _llama;

  @override
  final String name;

  static Future<PhoneEngine> load(File file, String name) async {
    final llama = await LlamaEngine.load(
      LlamaModel(ModelSource.path(file.path)),
      // Room for the longest piece a skill sends, plus its answer.
      params: Platform.isAndroid
          // Phone GPUs vary too much to rely on.
          ? const ModelParams(
              contextSize: 4096,
              preferredBackend: GpuBackend.cpu,
              gpuLayers: 0,
            )
          : const ModelParams(contextSize: 4096),
    );
    return PhoneEngine._(llama, name);
  }

  @override
  Future<Answer> run(
    Job job, {
    required int seed,
    required CancelToken cancel,
  }) async {
    final watch = Stopwatch()..start();
    unawaited(cancel.whenCancelled.then((_) => _llama.cancelGeneration()));
    try {
      final completion = await _llama
          .create(
            [
              if (job.system.isNotEmpty)
                LlamaChatMessage.fromText(
                  role: LlamaChatRole.system,
                  text: job.system,
                ),
              LlamaChatMessage.fromText(
                role: LlamaChatRole.user,
                text: job.prompt,
              ),
            ],
            params: GenerationParams(
              maxTokens: job.maxTokens,
              temp: job.temperature,
              seed: seed,
            ),
            enableThinking: false,
          )
          .collect();
      if (cancel.isCancelled) throw EngineException('Cancelled');
      return Answer(
        completion.text.trim(),
        tokens: completion.usage?.completionTokens ?? 0,
        elapsed: watch.elapsed,
      );
    } on LlamaException catch (e) {
      throw EngineException('$e');
    }
  }

  @override
  Future<void> dispose() => _llama.dispose();
}

/// An engine that holds memory until it is disposed.
abstract interface class DisposableEngine implements Engine {
  Future<void> dispose();
}
