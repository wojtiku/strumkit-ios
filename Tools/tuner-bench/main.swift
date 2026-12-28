// Runs the corpus through the Reading engine the app runs, built for the Mac.
//   strumkit-bench <corpusDir> <out.json> [precise|reference]
import Foundation

struct Case: Decodable { var name: String; var file: String; var rate: Double; var instrument: String }
/// One hop. `fresh`: something was measured on it. `held`: the display calls the reading old.
/// They differ while a reading that has gone missing is still shown as it was.
struct Frame: Encodable { var t: Double; var fresh: Bool; var held: Bool; var midi: Int?; var cents: Double?; var inTune: Bool? }

let arguments = CommandLine.arguments
let directory = URL(fileURLWithPath: arguments[1])
let pipeline: ReadingEngine.Pipeline = arguments.count > 3 && arguments[3] == "reference" ? .reference : .precise
let cases = try JSONDecoder().decode([Case].self, from: Data(contentsOf: directory.appendingPathComponent("manifest.json")))
var results: [String: [Frame]] = [:]
var worst = 0.0, total = 0.0, hops = 0
for c in cases {
    let data = try Data(contentsOf: directory.appendingPathComponent(c.file))
    let samples = data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
    let instrument: InstrumentCategory = c.instrument == "guitar" ? .guitar : .ukulele
    let engine = ReadingEngine(
        configuration: .init(Tuning.resolve(
            instrument: instrument, tuningId: instrument == .guitar ? "standard" : "high-g",
            customMidi: [], mode: .auto, a4: 440)),
        sampleRate: c.rate, pipeline: pipeline)
    var frames: [Frame] = []
    var shown: TunerReading?
    var i = 0
    while i < samples.count {
        // What a 10 ms hardware buffer delivers.
        let end = min(i + 480, samples.count)
        let began = DispatchTime.now().uptimeNanoseconds
        let out = engine.push(Array(samples[i..<end]), sampleRate: c.rate)
        let ms = Double(DispatchTime.now().uptimeNanoseconds - began) / 1e6
        if !out.isEmpty { worst = max(worst, ms); total += ms; hops += out.count }
        for hop in out {
            if hop.display != .unchanged { shown = hop.display.reading }
            let reading = shown
            frames.append(Frame(
                t: Double(end) / c.rate, fresh: hop.trace.tracked != nil, held: reading?.freshness == .held,
                midi: reading?.aim.target?.midi, cents: reading?.displayCents, inTune: reading?.inTune))
        }
        i = end
    }
    results[c.name] = frames
}
try JSONEncoder().encode(results).write(to: URL(fileURLWithPath: arguments[2]))
print(String(format: "%d hops, %.2f ms mean, %.2f ms worst", hops, total / Double(max(hops, 1)), worst))
