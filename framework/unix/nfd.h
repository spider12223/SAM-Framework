// The two functions of Native File Dialog that Barony calls (its Workshop upload window), for Linux and macOS.
// Written for S.A.M: see sam_unix.cpp.
#pragma once
#ifdef __cplusplus
extern "C" {
#endif
typedef char nfdchar_t;
typedef enum { NFD_ERROR, NFD_OKAY, NFD_CANCEL } nfdresult_t;
nfdresult_t NFD_PickFolder(const nfdchar_t* defaultPath, nfdchar_t** outPath); // *outPath: free() it
const char* NFD_GetError(void);
#ifdef __cplusplus
}
#endif
