# acoustic-core

What is in a sound, and when. A small Swift package that measures a recording and
finds where each sound of a known sequence starts and ends: speech, singing, and
the clicks, bangs and chopped-up voices in between.

It knows nothing about songs, lyrics, subtitles or apps. It comes from
[Protoke](https://github.com/snepssen/protoke), which uses it to light up the
sounds inside a sung word.

## Now

**`AudioFiles`**, for 0.6.0. `AudioDecoder` reads file information and
PCM, with the system decoder on macOS and a WAV reader on Linux and Windows.
It can change the sample rate with a windowed-sinc filter and return stereo
or mono. On macOS, `MonoAudioFile` also reads a time range with the system
rate converter, averaging the channels before conversion. Applications supply
their own fallback for files the reader cannot open.

**`AcousticSignal`**, for 0.1.0. Measured, never learned.

- `Measurements`: 94 values every 2.5 ms in three window lengths. Level, colour,
  attack, release, change of shape, voicing and pitch.
- `PitchTrack`: the melody of one voice, 55 to 1140 Hz, every 10 ms.
- `Spectrogram`, for 0.5.0: which frequencies are in the sound, frame by frame, with
  level, change, brightness and, if asked for, pitch.
- `VoiceChannels`, for 0.5.0: what one voice does every 10 ms. Level, low and high part,
  noisiness, change, brightness, pitch and voicing.
- `RealTransform` and `AnyLengthTransform`: the transforms under them.

**`PhonemeRecognition`**, for 0.3.0. Which phonemes are heard when: 391 IPA
labels, a row every 20 ms, on the processor. Long recordings go through in
16-second windows that join without a seam. `ModelRuntime` under it opens the
ONNX Runtime library an app names and runs a model with it.

**`SoundTiming`**, for 0.2.0. Where known sounds are, and how sure that is.

```swift
import AcousticSignal
import ModelRuntime
import PhonemeRecognition
import SoundTiming

// voice16 and voice48 are the same recording at 16 and 48 kHz, one channel each
let recogniser = try PhonemeRecogniser(OnnxRuntime(library: library), model: phonemeModel, vocabulary: vocabulary)
let heard = try recogniser.listen(Recording(samples: voice16))

let model = try SoundModel.load(timingModel)
let timer = try SoundTimer(model: model, pcm: voice48, rate: 48_000, phonemes: heard)

let sounds = ["s", "n", "oʊ"].compactMap { ipa in model.kind(ipa).map { (ipa: ipa, kind: $0) } }
for sound in timer.time(sounds, from: 12.40, to: 12.95)?.sounds ?? [] {
    print(sound.start, sound.end, sound.near, sound.origin)
}
```

The timer needs to know which sounds to look for, in order, from a dictionary or
a pronouncer, and roughly where, to some tens of milliseconds. A separated voice
works best. Another recogniser fits if it writes IPA and has a blank, but the
timing model was fitted to this one.

`SequenceSearch` comes before that when nothing is known of the place: it finds a
long known sequence, such as a line or a scene, in what the recogniser heard, and
leaves out what was not said.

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

## What you need beside it

Nothing below is in this repository, and nothing is downloaded by it. An app
fetches the files and compares their checksums.

| File | Size | Licence | From |
|---|---|---|---|
| ONNX Runtime, 1.24 or later | about 30 MB | MIT, Microsoft | [Releases](https://github.com/microsoft/onnxruntime/releases) |
| `model_quantized.onnx` and `vocab.json` | 318 MB | Apache-2.0, Meta | [onnx-community](https://huggingface.co/onnx-community/wav2vec2-lv-60-espeak-cv-ft-ONNX), at the revision in `PhonemeRecogniser`, and the vocabulary from [facebook](https://huggingface.co/facebook/wav2vec2-lv-60-espeak-cv-ft). Checksums are in `PhonemeRecogniser` |
| `word-sounds.json` | 0.8 MB | MIT | [Protoke](https://github.com/snepssen/protoke/releases/tag/sound-timing-1.0.0), with its sources and credits. It learned from NB Tale, VocalSet and generated voices |

**Nothing else belongs here.** Protoke's older experimental pilot learned from
recordings that may not be passed on. Its models, and anything made from them,
never enter this repository. [PROVENANCE.md](PROVENANCE.md) has the rule.

## Use

macOS 14 or later. Recognition, `Spectrogram` and `VoiceChannels` also run on Linux
and Windows. `Measurements`, `PitchTrack` and `SoundTimer` use Accelerate, so elsewhere
their modules build and hold the portable parts alone.

```swift
.package(url: "https://github.com/snepssen/acoustic-core", from: "0.6.0"),
.product(name: "SoundTiming", package: "acoustic-core"),
```

`swift test` needs no model and no recordings. With `ACOUSTIC_CORE_ONNX_LIBRARY`
naming a library, it also runs a tiny model through it.

## Next

One piece at a time, each with its own version. See [ROADMAP.md](ROADMAP.md).

## Licence

MIT, copyright 2026 snepssen. See [LICENSE](LICENSE). The two ONNX Runtime headers
in `Sources/CModelRuntime` are Microsoft's, also MIT.
