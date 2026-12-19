import AstraCoach
import Foundation

let decoder = JSONDecoder()
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
while let line = readLine() {
  var output: Data
  do {
    let scene = try decoder.decode(Scene.self, from: Data(line.utf8))
    output = try encoder.encode(Astra.decide(scene))
  } catch {
    output = Data(
      #"{"action":"abstain","confidence":0,"message":"","reason":"invalid_json_or_schema","sources":[]}"#.utf8
    )
  }
  output.append(0x0A)
  FileHandle.standardOutput.write(output)
}
