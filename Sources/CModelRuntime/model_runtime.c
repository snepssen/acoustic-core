#include "model_runtime.h"
#include <stddef.h>
#include <stdio.h>

#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdlib.h>
#include <wchar.h>

// Long enough for any path Windows accepts. The caller frees it.
static wchar_t *wide(const char *text) {
    int count = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, text, -1, NULL, 0);
    if (count <= 0) return NULL;
    wchar_t *result = malloc((size_t)count * sizeof(wchar_t));
    if (!result) return NULL;
    MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, text, -1, result, count);
    for (wchar_t *c = result; *c; c++) if (*c == L'/') *c = L'\\';
    return result;
}

static void *library(const char *path, const char **error) {
    static char text[128];
    wchar_t *name = wide(path);
    HMODULE module = NULL;
    if (name) {
        DWORD flags = LOAD_LIBRARY_SEARCH_DEFAULT_DIRS;
        // The libraries beside a named one are its own.
        if ((name[0] && name[1] == L':') || (name[0] == L'\\' && name[1] == L'\\')) flags |= LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR;
        module = LoadLibraryExW(name, NULL, flags);
    }
    if (!module) {
        snprintf(text, sizeof text, "Windows error %lu", GetLastError());
        *error = text;
    }
    free(name);
    return module;
}

static void *symbol(void *library, const char *name) { return (void *)GetProcAddress((HMODULE)library, name); }

char *model_runtime_plain_path(const char *path) {
    wchar_t *name = wide(path);
    DWORD size = name ? GetShortPathNameW(name, NULL, 0) : 0;
    wchar_t *found = size ? malloc(size * sizeof(wchar_t)) : NULL;
    char *result = NULL;
    if (found && GetShortPathNameW(name, found, size) == size - 1) {
        const wchar_t *file = wcsrchr(found, L'\\');
        for (file = file ? file + 1 : found; *file && *file < 128; file++) {}
        int bytes = *file ? 0 : WideCharToMultiByte(CP_UTF8, 0, found, -1, NULL, 0, NULL, NULL);
        if (bytes > 0 && (result = malloc((size_t)bytes))) WideCharToMultiByte(CP_UTF8, 0, found, -1, result, bytes, NULL, NULL);
    }
    free(found);
    free(name);
    return result;
}
#else
#include <dlfcn.h>

static void *library(const char *path, const char **error) {
    void *library = dlopen(path, RTLD_NOW | RTLD_LOCAL);
    if (!library) *error = dlerror();
    return library;
}

static void *symbol(void *library, const char *name) { return dlsym(library, name); }
#endif

const OrtApi *model_runtime_open(const char *path, const char **version, const char **error) {
    void *opened = library(path, error);
    if (!opened) return NULL;
    typedef const OrtApiBase *(ORT_API_CALL *GetApiBase)(void);
    GetApiBase base = (GetApiBase)symbol(opened, "OrtGetApiBase");
    if (!base) {
        *error = "the library is not ONNX Runtime";
        return NULL;
    }
    *version = base()->GetVersionString();
    const OrtApi *api = base()->GetApi(ORT_API_VERSION);
    if (!api) *error = "the library is older than ONNX Runtime 1.24";
    return api;
}
