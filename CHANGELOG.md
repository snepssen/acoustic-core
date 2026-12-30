# Changelog

## 0.6.0

`AudioFiles` reads native audio on macOS and PCM WAV files on Linux and
Windows. It brings over Protoke's sinc rate converter and the macOS mono
reader shared by Protoke and subtitle-timer. The mono reader can seek and
convert a range without loading the complete recording.

## 0.5.0

`Spectrogram` and `VoiceChannels`, in `AcousticSignal`. The spectrum of a recording
frame by frame, with level, change, brightness and, if asked for, pitch. And what one
voice does every 10 ms: level, low and high part, noisiness, change, brightness, pitch
and voicing. Both take samples, not files, and run on macOS, Linux and Windows. They
are Protoke's, with the same numbers.

## 0.4.0

`SequenceSearch`. Which part of a recording belongs to which sound of a long known
sequence, and how a pronounced word is cut into the recogniser's own sounds. The
search is Protoke's `SequenceAligner`, without its lyrics.

## 0.3.2

The workaround of 0.3.0 and 0.3.1 now applies only where it is needed. ONNX
Runtime on Windows opens a model from any folder. It fails when the file's own
name has a letter outside the computer's alphabet. The notes to those versions
said "path", which was wrong.

## 0.3.1

On Windows a model with its weights in a second file opens under any name too,
also on drives without short file names. iOS is no longer built or tested.

## 0.3.0

The first published version. 0.1.0 and 0.2.0 were steps on the way and have no tag.

`PhonemeRecognition` and `ModelRuntime`. Phonemes from a recording at 16 kHz, in
windows that join without a seam, and the loader for ONNX Runtime under it.
On Windows a model
opens under any file name, which ONNX Runtime alone does not manage.
Protoke's phonemes, lyrics model, speech recognition and vocal separation run on
it. `Posteriors` moved to `AcousticSignal`; `SoundTiming` still offers it.

## 0.2.0

`SoundTiming`. Where each sound of a known sequence starts and ends inside a
stretch of time, how sure that is and how it was found. Protoke's word sounds use
it. The model file is the one Protoke publishes and is not included.

## 0.1.0

`AcousticSignal`. 94 measurements every 2.5 ms, a pitch track, and the transforms
under them.
