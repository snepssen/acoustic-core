# acoustic-core

What is in a sound, and when. Comes from Protoke, lives beside it.

- Nothing here may know about songs, lyrics, spelling, projects or apps.
- Read PROVENANCE.md before adding a model, a recording, or numbers fitted to one.
- One piece moves at a time, as its own minor version. A piece has moved when
  Protoke's output is byte for byte the same with it here. The checks, `same.py`
  for timing and `same2.py` for everything that runs a model, are in Protoke's development
  branch, because they read recordings that are not public.
- Own check: `swift test`. It needs no model and no recordings. GitHub runs it on macOS,
  Linux and Windows with a real ONNX Runtime, and builds for iOS.
- A version is a tag on `main`, set after those checks pass.
- Accuracy claims belong to Protoke's reports. This package changes no results.
