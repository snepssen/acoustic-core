# What moves here next

A piece moves when Protoke's results are the same with it here as with it there.
Until then it stays where it is. Names are Protoke's, some from its research, which
is not all public.

| Version | Piece | From | What has to be solved |
|---|---|---|---|
| 0.1.0 | Measurements and pitch | `ProtokeAcoustics/Pilot{Features,FFT,Pitch}` | Done. The pilot keeps its own copy, because its helper is qualified byte for byte |
| 0.2.0 | Timing of known sounds | `ProtokeAcoustics/WordSounds*` | Done. Spelling, syllables and display stayed in Protoke |
| 0.3.0 | The phoneme recogniser and its runtime | `AcousticWindowRunner`, `NativeONNXPhonemeModel`, `ProtokeOnnx`, `COnnxRuntime` | Done. Reading files, checksums, saved answers and the Core ML route stayed in Protoke. Another tool now needs nothing from Protoke |
| 0.4.0 | Search for a known sequence | `ProtokePhonetics/SequenceAlignment` | Done. A subtitle timer uses it. Protoke still has its own copy, to be compared and dropped |
| 0.5.0 | Spectrogram and voice channels | `Spectrogram`, `ChannelAnalyser` | Done. Reading files, moving the edges of words and the saved document stayed in Protoke |
| 0.6.0 | Reading and resampling sound | `ProtokeAudio`, `AnalysisAudio`, subtitle-timer `Sound` | `AudioFiles` uses system decoding on macOS and reads WAV on Linux and Windows. The apps provide FFmpeg fallback. Preserve the existing sample conversion on each path |
| later | Spectral microscope | Research | It loads a model that may not be passed on, and opens eight fixed songs. It needs the free model and any file. It also has a finer spectrum of its own, with windows of any length and reassignment, which `Spectrogram` does not replace |
| later | Page for marking sounds by ear | Research | One page out of two |
| later | Training and scoring | Research | Provenance checks have to come along |

The second tool is a subtitle timer. It needed one more piece from here, the search,
and nothing from Protoke, so the cut is in the right place.

## Open questions about the hearing itself

- Smooth changes between voiced sounds are often missed, and long notes are
  sometimes split.
- A speaker who leaves a sound out is noticed only by a second form of the model.
  That form did not carry over from speech to singing and is not published.
- It was checked on real singing with one unseen singer.
