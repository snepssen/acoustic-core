# acoustic-core

What is in a sound, and when. A small Swift package that measures a recording and
finds where each sound of a known sequence starts and ends: speech, singing, and
the clicks, bangs and chopped-up voices in between.

It knows nothing about songs, lyrics, subtitles or apps. It comes from
[Protoke](https://github.com/snepssen/protoke), which uses it to light up the
sounds inside a sung word.

## Now

**`AcousticSignal`**, for 0.1.0. Measured, never learned.

- `Measurements`: 94 values every 2.5 ms in three window lengths. Level, colour,
  attack, release, change of shape, voicing and pitch.
- `PitchTrack`: the melody of one voice, 55 to 1140 Hz, every 10 ms.
- `RealTransform` and `AnyLengthTransform`: the transforms under them.

**`SoundTiming`**, for 0.2.0. Where known sounds are, and how sure that is.

```swift
import SoundTiming

let model = try SoundModel.load(file)                    // word-sounds.json
let timer = try SoundTimer(model: model, pcm: samples, rate: 48_000, phonemes: heard)

let sounds = ["s", "n", "oʊ"].compactMap { ipa in model.kind(ipa).map { (ipa: ipa, kind: $0) } }
for sound in timer.time(sounds, from: 12.40, to: 12.95)?.sounds ?? [] {
    print(sound.start, sound.end, sound.near, sound.origin)
}
```

You give it four things:

1. **The recording**, one channel at its own rate. A separated voice is best.
2. **What a phoneme recogniser heard in it** (`Posteriors`). Any one that writes
   IPA and has a blank fits the interface. The model was fitted to
   `wav2vec2-lv-60-espeak-cv-ft` at 20 ms, so others need their own check.
3. **Which sounds to look for**, in order, from a dictionary or a pronouncer.
4. **Roughly where**, to some tens of milliseconds.

Every start says how it was found: `measured` (a change is heard there),
`inferred` (the sounds around it place it) or `interpolated` (only usual lengths
do, so don't show it as heard). `near` is the chance that it is within 30 ms.

`timer.evidence.unnamed(outside:)` lists voice outside the stretches you know:
missed words, breaths, laughs, effects. It gives them a time and no name.

## What it does not do

- It does not find words or write down what was said.
- It does not move the stretch you give it. Doing that made more corrections
  necessary, not fewer.
- It hears only what the recogniser and the measurements hear. A smooth glide
  between two vowels has no clear edge, and it says so with a low `near`.

## The model

`word-sounds.json` (0.8 MB, MIT) is
[published with Protoke](https://github.com/snepssen/protoke/releases/tag/sound-timing-1.0.0),
with its sources and credits. It is not in this repository, and an app should check
its checksum. It learned from NB Tale, VocalSet and generated voices.

**Nothing else belongs here.** Protoke's older experimental pilot learned from
recordings that may not be passed on. Its models, and anything made from them,
never enter this repository. [PROVENANCE.md](PROVENANCE.md) has the rule.

## Use

macOS 14 or iOS 17. On other systems both modules build and hold the portable
parts alone, because the measurements use Accelerate.

```swift
.package(path: "../acoustic-core"),
.product(name: "SoundTiming", package: "acoustic-core"),
```

`swift test` needs no model and no recordings.

## Next

One piece at a time, each with its own version. See [ROADMAP.md](ROADMAP.md).

## Licence

MIT, copyright 2026 snepssen. See [LICENSE](LICENSE).
