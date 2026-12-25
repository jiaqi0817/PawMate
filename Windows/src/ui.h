#pragma once

// Call from the normal Win32 message pump thread.
void uiOpen(bool settings = false);
void uiRefresh();
void uiShutdown();
bool uiVisible();
#include <string>
// Render into an existing folder for a clean install check, without opening windows.
bool uiProof(const std::wstring& outDir);
