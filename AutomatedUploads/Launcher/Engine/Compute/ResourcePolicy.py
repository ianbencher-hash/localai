#!/usr/bin/env python3
"""LocalAI central CPU resource policy. Standard-library only; Windows-safe."""
from __future__ import annotations
import ctypes
import json
import os
import sys
from pathlib import Path
from typing import Any

PRIORITY_CLASSES = {
    "Idle": 0x00000040,
    "BelowNormal": 0x00004000,
    "Normal": 0x00000020,
    "AboveNormal": 0x00008000,
}


def workspace_root_from_script(script_file: str | None = None) -> Path:
    candidate = Path(script_file or __file__).resolve()
    # .../Launcher/Engine/Compute/ResourcePolicy.py -> workspace root
    for parent in candidate.parents:
        if (parent / "Config").is_dir() and (parent / "Launcher").is_dir():
            return parent
    return Path(os.environ.get("LOCALAI_WORKSPACE_ROOT", r"C:\LocalAI")).resolve()


def load_policy(workspace_root: str | Path | None = None) -> dict[str, Any]:
    root = Path(workspace_root).resolve() if workspace_root else workspace_root_from_script()
    path = root / "Config" / "Compute" / "ResourcePolicy.json"
    if not path.is_file():
        return {"Global": {"ProcessPriority": "BelowNormal"}, "Tasks": {}}
    with path.open("r", encoding="utf-8-sig") as handle:
        data = json.load(handle)
    if not isinstance(data, dict):
        raise ValueError(f"Resource policy must be a JSON object: {path}")
    data["_path"] = str(path)
    return data


def task_settings(task: str, workspace_root: str | Path | None = None) -> dict[str, Any]:
    policy = load_policy(workspace_root)
    global_settings = policy.get("Global", {})
    task_settings = policy.get("Tasks", {}).get(task, {})
    merged = dict(global_settings)
    if isinstance(task_settings, dict):
        merged.update(task_settings)
    return merged


def apply_process_priority(priority: str = "BelowNormal") -> tuple[bool, str]:
    """Lower only this process priority; never changes the Windows power plan."""
    if os.name != "nt":
        return False, "Windows process priority not applicable"
    value = PRIORITY_CLASSES.get(str(priority), PRIORITY_CLASSES["BelowNormal"])
    try:
        kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
        kernel32.GetCurrentProcess.restype = ctypes.c_void_p
        kernel32.SetPriorityClass.argtypes = [ctypes.c_void_p, ctypes.c_uint32]
        kernel32.SetPriorityClass.restype = ctypes.c_int
        ok = bool(kernel32.SetPriorityClass(kernel32.GetCurrentProcess(), value))
        if not ok:
            return False, f"SetPriorityClass failed: {ctypes.get_last_error()}"
        return True, str(priority)
    except Exception as exc:
        return False, str(exc)


def apply_python_task(task: str, logger=print, workspace_root: str | Path | None = None) -> dict[str, Any]:
    """Apply env limits before importing numeric libraries; configure priority now."""
    settings = task_settings(task, workspace_root)
    threads = max(1, min(16, int(settings.get("TorchThreads", settings.get("WorkerCount", 1)))))
    interop = max(1, min(4, int(settings.get("TorchInteropThreads", 1))))
    for name in ("OMP_NUM_THREADS", "MKL_NUM_THREADS", "OPENBLAS_NUM_THREADS", "NUMEXPR_NUM_THREADS", "TOKENIZERS_PARALLELISM"):
        os.environ[name] = "false" if name == "TOKENIZERS_PARALLELISM" else str(threads)
    os.environ["LOCALAI_COMPUTE_TASK"] = task
    os.environ["LOCALAI_COMPUTE_THREADS"] = str(threads)
    priority = str(settings.get("ProcessPriority", "BelowNormal"))
    if bool(settings.get("ApplyPriorityToPythonTasks", True)):
        ok, detail = apply_process_priority(priority)
    else:
        ok, detail = False, "Process priority change disabled"
    delay = max(0, min(5000, int(settings.get("InterBatchDelayMs", settings.get("YieldMs", 0)))))
    result = {
        "Task": task,
        "TorchThreads": threads,
        "TorchInteropThreads": interop,
        "BatchSize": max(1, min(16, int(settings.get("BatchSize", 1)))),
        "InterBatchDelayMs": delay,
        "ProcessPriority": priority,
        "PriorityApplied": ok,
        "PriorityDetail": detail,
        "PolicyPath": str(load_policy(workspace_root).get("_path", "")),
    }
    if logger:
        logger(f"Compute policy {task}: threads={threads}; interop={interop}; batch={result['BatchSize']}; yield={delay}ms; priority={priority} ({detail})")
    return result


def configure_torch(torch_module, settings: dict[str, Any]) -> None:
    torch_module.set_num_threads(int(settings["TorchThreads"]))
    try:
        torch_module.set_num_interop_threads(int(settings["TorchInteropThreads"]))
    except Exception:
        # PyTorch may reject changes after its inter-op pool has initialized.
        pass


def run_self_test() -> int:
    cfg = task_settings("RAGEmbedding")
    assert int(cfg.get("TorchThreads", 0)) == 1
    assert int(cfg.get("TorchInteropThreads", 0)) == 1
    assert int(cfg.get("BatchSize", 0)) == 1
    assert int(cfg.get("InterBatchDelayMs", 0)) >= 500
    print("Resource policy self-test passed.")
    return 0


if __name__ == "__main__":
    raise SystemExit(run_self_test())
