// Writes the videos' soundtrack as raw stereo 32-bit float, 48 kHz, on stdout.
// Original and fully synthesized here: no samples, so nothing to license.
//
// 80 BPM. The beat is chosen so the shot changes in render.swift land on it
// (within 50 ms); if the shot lengths there change, re-time `chords`.
import Foundation

let sr = 48_000.0, length = 26.4667, beat = 0.748, origin = 0.216
let count = Int(length * sr)
let gain = 1.25   // about -16 LUFS, the level phones and feeds expect
var dryL = [Double](repeating: 0, count: count), dryR = dryL   // straight to the output
var wetL = dryL, wetR = dryL                                   // into the reverb

func hz(_ midi: Int) -> Double { 440 * pow(2, Double(midi - 69) / 12) }
func time(_ b: Double) -> Double { origin + b * beat }
func smooth(_ x: Double) -> Double { let c = min(max(x, 0), 1); return c * c * (3 - 2 * c) }

func add(_ i: Int, _ v: Double, pan: Double, wet: Double) {
  let l = v * cos((pan + 1) * .pi / 4), r = v * sin((pan + 1) * .pi / 4)
  dryL[i] += l * (1 - wet); dryR[i] += r * (1 - wet); wetL[i] += l * wet; wetR[i] += r * wet
}

/// A warm held note: three slightly detuned voices that swell in and out.
func pad(_ midi: Int, from a: Double, to b: Double, gain: Double, attack: Double) {
  let release = 1.5
  for (v, cents) in [-5.0, 0, 5].enumerated() {
    let f = hz(midi) * pow(2, cents / 1200), phase = Double(midi * 7 + v * 13)
    for i in max(0, Int(a * sr))..<min(count, Int((b + release) * sr)) {
      let t = Double(i) / sr
      let env = smooth((t - a) / attack) * (1 - smooth((t - b) / release))
      let w = 2 * Double.pi * f * t + phase
      let bright = 0.75 + 0.25 * sin(2 * .pi * 0.11 * t + phase)
      let s = sin(w) + bright * (0.26 * sin(2 * w) + 0.10 * sin(3 * w) + 0.035 * sin(4 * w))
      add(i, s * env * gain / 3, pan: Double(v - 1) * 0.7, wet: 0.5)
    }
  }
}

/// A felt-piano note: soft hammer, and overtones that die before the fundamental.
func key(_ midi: Int, at a: Double, gain: Double, pan: Double) {
  let f = hz(midi)
  for i in max(0, Int(a * sr))..<min(count, Int((a + 4.5) * sr)) {
    let t = Double(i) / sr - a
    var s = 0.0
    for k in 1...6 {
      let n = Double(k), fk = f * n * (1 + 0.0003 * n * n)
      if fk > 9000 { break }
      s += sin(2 * .pi * fk * t) * exp(-t * (0.9 + 1.1 * n)) / pow(n, 1.9)
    }
    add(i, s * smooth(t / 0.012) * (1 - smooth((t - 3.5) / 1)) * gain, pan: pan, wet: 0.42)
  }
}

// MARK: Score

/// Start and end beat, bass, pad, and the notes the piano walks through.
let chords: [(Double, Double, Int, [Int], [Int])] = [
  (-0.2, 3, 35, [54, 57, 62], [66, 74]),                      // hook: B minor, unsettled
  (3, 7, 43, [55, 59, 66], [67, 74, 71, 78]),                 // the door: G major 7
  (7, 12, 38, [57, 62, 64], [69, 74, 76, 81, 78]),            // pick a profile: D add 9
  (12, 17, 45, [57, 61, 64], [69, 76, 73, 81, 76]),           // the Watch joins: A
  (17, 21, 43, [59, 62, 66], [71, 74, 78, 83]),               // garden: G major 7, higher
  (21, 26, 35, [57, 62, 66], [69, 74, 78, 81, 78]),           // score: B minor 7
  (26, 30, 45, [57, 62, 64], [74, 76, 81, 76]),               // widgets: A sus, waiting
  (30, 35, 38, [57, 62, 64, 66], []),                         // end card: home, D add 9
]
for (n, c) in chords.enumerated() {
  let a = time(c.0), b = time(c.1), first = n == 0
  for m in c.3 { pad(m, from: a - (first ? 0 : 0.25), to: b - 0.25, gain: first ? 0.10 : 0.13, attack: first ? 0.5 : 0.9) }
  pad(c.2 + 12, from: a, to: b - 0.2, gain: 0.10, attack: 0.5)
  if !first { key(c.2 + 12, at: a, gain: 0.20, pan: -0.1) }
  for (i, m) in c.4.enumerated() {
    let at = first ? time(Double(i) * 1.5) : time(c.0 + Double(i))
    key(m, at: at, gain: i == 0 ? 0.21 : 0.15, pan: i % 2 == 0 ? -0.35 : 0.35)
    // From the moment a session starts, a quiet echo on the off-beat keeps it moving.
    if n >= 2 && n <= 6 { key(m - 12, at: at + beat / 2, gain: 0.075, pan: i % 2 == 0 ? 0.5 : -0.5) }
  }
}
// The last chord is rolled, not struck, and left to ring.
for (i, m) in [62, 69, 74, 78, 86].enumerated() { key(m, at: time(30) + Double(i) * 0.13, gain: 0.2 - Double(i) * 0.018, pan: -0.4 + Double(i) * 0.2) }
// Fireflies over the garden.
for (b, m, p) in [(17.75, 90, 0.6), (18.75, 95, -0.6), (19.5, 93, 0.3), (20.25, 98, -0.2)] { key(m, at: time(b), gain: 0.035, pan: p) }

// MARK: Reverb: eight damped delay lines feeding each other, about 3 s long

let sizes = [1453, 1753, 2017, 2371, 2689, 3041, 3373, 3727]
var lines = sizes.map { [Double](repeating: 0, count: $0) }, heads = [Int](repeating: 0, count: 8), damp = [Double](repeating: 0, count: 8)
let decay = sizes.map { pow(10, -3 * Double($0) / sr / 3.0) }
var out = [Float](repeating: 0, count: count * 2)
for i in 0..<count {
  var tap = [Double](repeating: 0, count: 8), sum = 0.0
  for k in 0..<8 {
    damp[k] += 0.42 * (lines[k][heads[k]] - damp[k])
    tap[k] = damp[k] * decay[k]; sum += tap[k]
  }
  for k in 0..<8 {
    lines[k][heads[k]] = (k % 2 == 0 ? wetL[i] : wetR[i]) + tap[k] - sum / 4
    heads[k] = (heads[k] + 1) % sizes[k]
  }
  let t = Double(i) / sr
  let master = smooth(t / 0.15) * (1 - smooth((t - (length - 1.6)) / 1.55)) * gain
  let l = dryL[i] + wetL[i] * 0.4 + (tap[0] + tap[2] - tap[4] + tap[6]) * 0.42
  let r = dryR[i] + wetR[i] * 0.4 + (tap[1] + tap[3] - tap[5] + tap[7]) * 0.42
  out[i * 2] = Float(l * master); out[i * 2 + 1] = Float(r * master)
}
out.withUnsafeBytes { FileHandle.standardOutput.write(Data($0)) }
