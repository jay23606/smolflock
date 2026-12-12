// Lets SmolFlock use the language model that is built into macOS.
// Reads one JSON job on stdin and prints the answer, as `--cmd` expects.

import Foundation
import FoundationModels

struct Job: Decodable {
  let system: String
  let prompt: String
  let max_tokens: Int
  let temperature: Double
}

func stop(_ message: String) -> Never {
  FileHandle.standardError.write(Data((message + "\n").utf8))
  exit(1)
}

@main
struct AppleFM {
  static func main() async {
    guard case .available = SystemLanguageModel.default.availability else {
      stop("Turn on Apple Intelligence in System Settings to use this model.")
    }
    do {
      let input = FileHandle.standardInput.readDataToEndOfFile()
      let job = try JSONDecoder().decode(Job.self, from: input)
      let session = LanguageModelSession(instructions: job.system)
      let options = GenerationOptions(
        temperature: job.temperature,
        maximumResponseTokens: job.max_tokens
      )
      print(try await session.respond(to: job.prompt, options: options).content)
    } catch {
      stop("\(error)")
    }
  }
}
