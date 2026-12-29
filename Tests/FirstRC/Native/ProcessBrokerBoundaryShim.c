#define WIN32_LEAN_AND_MEAN
#define _WIN32_WINNT 0x0601
#include <windows.h>
#include <stdint.h>
#include <stdio.h>
#include <wchar.h>
#include <stdlib.h>
#include <strsafe.h>
#pragma comment(lib, "strsafe.lib")

typedef void (CALLBACK *LOCALAI_BOUNDARY_CALLBACK)(LPCWSTR marker);

static BOOL AppendEvidence(const wchar_t *path, const char *jsonLine) {
    HANDLE file;
    DWORD written = 0;
    DWORD length = (DWORD)lstrlenA(jsonLine);
    BOOL ok;
    if (path == NULL || path[0] == L'\0' || jsonLine == NULL) {
        SetLastError(ERROR_INVALID_PARAMETER);
        return FALSE;
    }
    file = CreateFileW(path, FILE_APPEND_DATA,
        FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
        NULL, OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, NULL);
    if (file == INVALID_HANDLE_VALUE) return FALSE;
    ok = WriteFile(file, jsonLine, length, &written, NULL);
    if (!ok || written != length) {
        DWORD error = ok ? ERROR_WRITE_FAULT : GetLastError();
        CloseHandle(file);
        SetLastError(error);
        return FALSE;
    }
    if (!FlushFileBuffers(file)) {
        DWORD error = GetLastError();
        CloseHandle(file);
        SetLastError(error);
        return FALSE;
    }
    CloseHandle(file);
    return TRUE;
}

static BOOL WriteShimEvent(const wchar_t *eventName, const wchar_t *apiName,
                           BOOL nativeSuccess, DWORD nativeLastError,
                           DWORD processId, DWORD threadId, uint64_t creationTime,
                           uint64_t observerHandle, DWORD observerError,
                           DWORD previousSuspendCount, BOOL identityEvidenceValid) {
    wchar_t path[32768];
    char line[2048];
    int converted;
    BOOL written;
    DWORD appendError;
    DWORD n = GetEnvironmentVariableW(L"LOCALAI_P6B_BOUNDARY_EVIDENCE_PATH", path, (DWORD)(sizeof(path)/sizeof(path[0])));
    if (n == 0 || n >= (DWORD)(sizeof(path)/sizeof(path[0]))) {
        SetLastError(n == 0 ? ERROR_ENVVAR_NOT_FOUND : ERROR_BUFFER_OVERFLOW);
        return FALSE;
    }
    converted = _snprintf_s(line, sizeof(line), _TRUNCATE,
        "{\"event\":\"%S\",\"api\":\"%S\",\"nativeSuccess\":%u,\"nativeLastError\":%lu,\"processId\":%lu,\"threadId\":%lu,\"processCreationFileTimeUtc\":%llu,\"controllerObserverHandle\":%llu,\"controllerObserverDuplicateError\":%lu,\"previousSuspendCount\":%lu,\"identityEvidenceValid\":%u}\n",
        eventName, apiName, nativeSuccess ? 1U : 0U, (unsigned long)nativeLastError,
        (unsigned long)processId, (unsigned long)threadId,
        (unsigned long long)creationTime, (unsigned long long)observerHandle,
        (unsigned long)observerError, (unsigned long)previousSuspendCount,
        identityEvidenceValid ? 1U : 0U);
    if (converted < 0) {
        SetLastError(ERROR_INSUFFICIENT_BUFFER);
        return FALSE;
    }
    written = AppendEvidence(path, line);
    appendError = written ? ERROR_SUCCESS : GetLastError();
    SetLastError(appendError);
    return written;
}

static DWORD GetControllerObserverPid(void) {
    wchar_t value[32];
    DWORD n = GetEnvironmentVariableW(L"LOCALAI_P6B_BOUNDARY_OBSERVER_PID", value, (DWORD)(sizeof(value)/sizeof(value[0])));
    if (n == 0 || n >= (DWORD)(sizeof(value)/sizeof(value[0]))) return 0;
    return (DWORD)_wtol(value);
}

static BOOL DuplicateControllerObserver(HANDLE processHandle, uint64_t *remoteValue, DWORD *errorValue) {
    DWORD targetPid = GetControllerObserverPid();
    HANDLE target = NULL;
    HANDLE remote = NULL;
    if (remoteValue == NULL || errorValue == NULL || targetPid == 0) {
        if (errorValue != NULL) *errorValue = ERROR_INVALID_PARAMETER;
        return FALSE;
    }
    *remoteValue = 0;
    *errorValue = ERROR_SUCCESS;
    target = OpenProcess(PROCESS_DUP_HANDLE, FALSE, targetPid);
    if (target == NULL) {
        *errorValue = GetLastError();
        return FALSE;
    }
    if (!DuplicateHandle(GetCurrentProcess(), processHandle, target, &remote,
            SYNCHRONIZE | PROCESS_QUERY_LIMITED_INFORMATION, FALSE, 0)) {
        *errorValue = GetLastError();
        CloseHandle(target);
        return FALSE;
    }
    *remoteValue = (uint64_t)(uintptr_t)remote;
    CloseHandle(target);
    return TRUE;
}

__declspec(dllexport)
BOOL WINAPI LocalAI_CreateProcessW(
    LPCWSTR applicationName, LPWSTR commandLine,
    LPSECURITY_ATTRIBUTES processAttributes,
    LPSECURITY_ATTRIBUTES threadAttributes,
    BOOL inheritHandles, DWORD creationFlags, LPVOID environment,
    LPCWSTR currentDirectory, LPSTARTUPINFOEXW startupInfo,
    LPPROCESS_INFORMATION processInformation,
    LOCALAI_BOUNDARY_CALLBACK callback) {

    BOOL nativeResult;
    DWORD nativeError;
    FILETIME creation = {0}, exitTime = {0}, kernelTime = {0}, userTime = {0};
    DWORD processId = 0, threadId = 0, observerError = ERROR_SUCCESS;
    uint64_t creationFileTime = 0, observerValue = 0;
    BOOL identityOk = FALSE, evidenceOk = FALSE;
    wchar_t marker[1024];

    if (processInformation == NULL || startupInfo == NULL) {
        SetLastError(ERROR_INVALID_PARAMETER);
        return FALSE;
    }

    if (!WriteShimEvent(L"CreateProcessWShimEntered", L"CreateProcessW", FALSE,
            ERROR_SUCCESS, 0, 0, 0, 0, ERROR_SUCCESS, 0, TRUE)) {
        /* Result evidence will also fail; preserve the real API call semantics. */
    }

    nativeResult = CreateProcessW(applicationName, commandLine, processAttributes,
        threadAttributes, inheritHandles, creationFlags, environment,
        currentDirectory, (LPSTARTUPINFOW)startupInfo, processInformation);
    nativeError = GetLastError();

    if (nativeResult) {
        processId = GetProcessId(processInformation->hProcess);
        threadId = GetThreadId(processInformation->hThread);
        if (GetProcessTimes(processInformation->hProcess, &creation, &exitTime, &kernelTime, &userTime)) {
            creationFileTime = ((uint64_t)creation.dwHighDateTime << 32) | creation.dwLowDateTime;
            identityOk = processId == processInformation->dwProcessId &&
                threadId == processInformation->dwThreadId && creationFileTime != 0;
        }
        if (!DuplicateControllerObserver(processInformation->hProcess, &observerValue, &observerError)) {
            /* A failed exact-handle transfer is evidence failure, never PID fallback. */
        }
    }

    evidenceOk = WriteShimEvent(L"CreateProcessWNativeResultCaptured", L"CreateProcessW",
        nativeResult, nativeError, processId, threadId, creationFileTime,
        observerValue, observerError, 0, identityOk && observerValue != 0);

    StringCchPrintfW(marker, sizeof(marker)/sizeof(marker[0]),
        L"CreateProcessWNativeResultHeldBeforeManagedReturn|ok=%u|last_error=%lu|pid=%lu|tid=%lu|creation=%llu|observer=%llu|observer_error=%lu|evidence_durable=%u",
        nativeResult ? 1U : 0U, (unsigned long)nativeError,
        (unsigned long)processId, (unsigned long)threadId,
        (unsigned long long)creationFileTime, (unsigned long long)observerValue,
        (unsigned long)observerError, evidenceOk && identityOk && observerValue != 0 ? 1U : 0U);
    if (callback != NULL) callback(marker);

    /* Restore the kernel32 result's last-error value after all instrumentation. */
    SetLastError(nativeError);
    return nativeResult;
}

__declspec(dllexport)
DWORD WINAPI LocalAI_ResumeThread(HANDLE threadHandle, LOCALAI_BOUNDARY_CALLBACK callback) {
    DWORD nativeResult;
    DWORD nativeError;
    DWORD threadId;
    DWORD processId;
    BOOL evidenceOk;
    BOOL identityOk;
    wchar_t marker[768];

    if (threadHandle == NULL || threadHandle == INVALID_HANDLE_VALUE) {
        SetLastError(ERROR_INVALID_HANDLE);
        return 0xffffffffU;
    }

    threadId = GetThreadId(threadHandle);
    processId = GetProcessIdOfThread(threadHandle);
    if (!WriteShimEvent(L"ResumeThreadShimEntered", L"ResumeThread", FALSE,
            ERROR_SUCCESS, processId, threadId, 0, 0, ERROR_SUCCESS, 0, TRUE)) {
        /* Missing entry evidence is a hard harness failure at the oracle. */
    }
    nativeResult = ResumeThread(threadHandle);
    nativeError = GetLastError();
    identityOk = processId != 0 && threadId != 0 && nativeResult != 0xffffffffU;

    evidenceOk = WriteShimEvent(L"ResumeThreadShimNativeResultCaptured", L"ResumeThread",
        nativeResult != 0xffffffffU, nativeError, processId, threadId,
        0, 0, ERROR_SUCCESS, nativeResult, identityOk);

    StringCchPrintfW(marker, sizeof(marker)/sizeof(marker[0]),
        L"ResumeThreadNativeResultHeldBeforeManagedReturn|previous_suspend_count=%lu|last_error=%lu|pid=%lu|tid=%lu|evidence_durable=%u",
        (unsigned long)nativeResult, (unsigned long)nativeError,
        (unsigned long)processId, (unsigned long)threadId, evidenceOk && identityOk ? 1U : 0U);
    if (callback != NULL) callback(marker);

    SetLastError(nativeError);
    return nativeResult;
}

BOOL WINAPI DllMain(HINSTANCE instance, DWORD reason, LPVOID reserved) {
    (void)instance; (void)reason; (void)reserved;
    return TRUE;
}
