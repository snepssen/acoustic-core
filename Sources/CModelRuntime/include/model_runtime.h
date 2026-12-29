#ifndef MODEL_RUNTIME_H
#define MODEL_RUNTIME_H

#include "onnxruntime_c_api.h"

/// Opens the ONNX Runtime library at `path` and returns its C API, or NULL
/// with a reason in `error`. The library stays open for the process.
const OrtApi *model_runtime_open(const char *path, const char **version, const char **error);

#ifdef _WIN32
/// The short name of the file at `path`, when Windows has one in plain ASCII. The caller frees it.
char *model_runtime_plain_path(const char *path);
#endif

#endif
