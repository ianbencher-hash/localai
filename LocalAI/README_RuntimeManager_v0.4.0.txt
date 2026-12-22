LOCALAI MODEL RUNTIME MANAGER v0.4.0
====================================

PURPOSE
-------
Adds a dedicated Runtime Manager module for the existing LocalAI launcher.
It uses the installed KoboldCpp model selector and the model launch profiles
already under Config\ModelProfiles\KoboldCpp. It does not replace KoboldCpp,
Open WebUI, the chat coordinator, or the generation-pipeline module.

INSTALLATION
------------
1. Close the LocalAI main launcher. KoboldCpp/Open WebUI may remain running.
2. Extract the complete ZIP directly into C:\LocalAI, preserving directories.
3. Run Apply_RuntimeManager_v0.4.0.bat.
4. Restart Start_LocalAI.bat.
5. Select Model Runtime Manager.

The installer backs up overwritten files under Backups\RuntimeManager_v0.4.0.
This is an additive module. It does not overwrite existing launcher modules.

MENU
----
1. Load a model / switch the loaded model
   If no KoboldCpp instance is active, invokes the existing KoboldCpp selector
   in CoordinatorMode. If a verified LocalAI-managed model is active, asks for
   confirmation, stops it, waits for both the process and port to release, then
   invokes the existing selector. After selection it waits for GET /v1/models,
   verifies the recorded PID and process identity, and reports the loaded GGUF.

2. Show runtime status and ownership checks
   Displays the recorded GGUF, process ID, API model ID, port owner and whether
   the manager can safely stop/switch the current process.

3. Unload the active model
   Stops only a process that passes the launcher state, executable path and
   command-line model-path checks. It waits for process exit and port release.
   Open WebUI is left running; it will temporarily have no model backend.

4. Open Runtime Manager logs
   Opens Logs\RuntimeManager.

SAFETY RULES
------------
- The manager only operates on the configured loopback endpoint and port.
- It requires the existing Launcher\State\koboldcpp-port-{port}.json record.
- ManagedByLauncher must be true.
- The recorded PID must still exist and its executable must match the configured
  KoboldCpp executable path.
- The process command line must contain the exact GGUF path from the state file.
- If the configured port is owned by a different PID, it must be a verified
  descendant of the recorded model process; unrelated port owners disable stop/switch.
- If any ownership check fails, no process is stopped or replaced.
- An unmanaged or manually started KoboldCpp instance is never terminated.
- If shutdown times out, no replacement model is launched.
- If startup times out, the manager does not kill the process automatically.

MODEL SWITCHING BEHAVIOUR
-------------------------
The manager reuses the existing KoboldCpp model selector and launch profiles.
Backend, context size, GPU layers, projector and port remain governed by the
selected model's Config\ModelProfiles\KoboldCpp\*.json file.

The manager verifies the loaded model using both the launcher state record and
GET /v1/models. The API model ID is displayed for diagnostic purposes; the exact
GGUF identity comes from the launcher's verified state and process command line.

Open WebUI remains running during model switching. Its provider endpoint remains
http://127.0.0.1:5001/v1 by default. Refresh the Open WebUI browser tab if the
new model does not immediately appear.

LIMITATIONS IN THIS VERSION
---------------------------
- One configured KoboldCpp instance/port is managed at a time.
- No automatic model switching inside a multi-stage pipeline yet.
- No automatic VRAM estimates or forced GPU-memory cleanup.
- No process-tree termination. The manager terminates only the verified recorded
  KoboldCpp process and requires the port to release before proceeding.
- Model load success still depends on KoboldCpp's console/runtime output and the
  configured startup timeout.

CONFIGURATION
-------------
Config\RuntimeManager.json:
- ShutdownTimeoutSeconds: default 30.
- StartupTimeoutSeconds: default 1200.
- PollIntervalSeconds: default 3.

The host, port, executable and model selector are read from Config\Launcher.json
and the existing KoboldCpp module. No duplicate port or executable settings are
introduced.

LOGS
----
Logs\RuntimeManager\runtime-manager.log

TESTING
-------
First use option 2 (status) to inspect the currently running model. Confirm that
it reports a verified launcher-managed process. Only then test option 1 to switch
models. A successful switch should show the exact GGUF path, API model ID, PID
and configured port. If status says management is not verified, do not attempt
manual process termination through this module; the refusal is intentional.

The update was statically checked in the build environment. It has not been
executed on the target Windows installation. The first status check on the user's
machine is the practical verification of the process identity assumptions.
