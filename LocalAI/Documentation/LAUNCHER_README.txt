LOCALAI LAUNCHER FOUNDATION - VERSION 0.2.0
========================================

INSTALLATION
------------
1. Extract the contents of this package directly into C:\LocalAI.
2. Allow the package to create or add the Launcher, Config and Documentation files.
3. Start the launcher with C:\LocalAI\Start_LocalAI.bat.

The package does not move, delete or overwrite model files, application files or the RAG library.
It assumes the workspace folders Applications and Models already exist, but the PowerShell
launcher creates its own required state/log folders if they are missing.

ARCHITECTURE
------------
Start_LocalAI.bat is the fixed entry point.
Launcher\Core\Launcher.ps1 discovers immediate child folders of Launcher\Modules that contain
an enabled, valid module.json. The module menu is therefore not hard-coded into the BAT file.

To add a module later:
- Create a new folder under Launcher\Modules.
- Add module.json with Id, Name, Description, EntryPoint, Enabled and Order.
- Add the referenced PowerShell entry point.
- The next launcher start discovers it automatically.

The launcher validates that an entry point remains inside its own module folder. It does not
execute arbitrary scripts simply because they happen to be placed under Launcher\Modules.

KOBOLDCPP MODULE
----------------
Expected executable:
Applications\KoboldCpp\koboldcpp-nocuda.exe

Models are discovered recursively under:
Models\GGUF

Vision projectors are expected under:
Models\VisionProjectors

Per-model profiles are stored under:
Config\ModelProfiles\KoboldCpp

New GGUF chat models are detected automatically. If no profile exists, a starter JSON profile
is generated when that model is selected. The profile can then be edited with a text editor.
Files identified as mmproj projectors are not treated as chat models. Files with 'reranker',
'embedding' or obvious audio-specialist names are detected but not offered as ordinary chat models.

STARTER PROFILE DEFAULTS
------------------------
Backend: Vulkan
GPU layers: -1 (KoboldCpp automatic fitting when a GPU backend is detected)
Context: 4096 tokens
Port: 5001
Host: 127.0.0.1 (local computer only)
Browser: open when model has loaded
Threads: KoboldCpp default

These settings are conservative initial test values, not benchmarked or guaranteed to fit every
model. In particular, context size affects RAM/VRAM use. Edit each model's JSON profile after
observing actual loading behaviour. The module uses the AMD-friendly Vulkan backend exposed by
the KoboldCpp nocuda build; if the binary cannot initialise Vulkan it may fall back to CPU, so
inspect the KoboldCpp runtime console.

PROCESS SAFETY
--------------
- The launcher does not start KoboldCpp when the main dashboard opens.
- Selecting a model is an explicit action.
- It checks for an existing process using the configured KoboldCpp executable before starting
  another instance.
- It checks whether the requested port is already occupied.
- It only offers to stop processes that it previously launched and recorded, and verifies the
  executable path before sending a stop signal.
- It does not stop manually started processes.
- It binds KoboldCpp to 127.0.0.1 by default. Do not change this to a public/network interface
  unless you intentionally configure authentication and understand the exposure.

DIAGNOSTICS
-----------
KoboldCpp module option 6 runs --version and --help separately and writes the results to:
Inventory\KoboldCpp_Version.txt
Inventory\KoboldCpp_Help.txt
No model is loaded by this diagnostic action.

MODEL CATALOGUE
---------------
Config\ModelCatalog.json records the installed models observed in the 2026-12-17 inventory
and the additional models reported by the user as being in JDownloader or planned.
The live launcher uses the filesystem, not this catalogue, to decide which GGUF files are
actually available to launch.

RAG PATH
--------
Config\Launcher.json currently records C:\RAG. When the library moves to E:\RAG, change the
RagRoot value there. The current KoboldCpp module does not need to access the RAG library.

LOGS AND STATE
--------------
Logs\Launcher\launcher.log
Logs\KoboldCpp\koboldcpp-module.log
Launcher\State\koboldcpp-port-*.json

If you manually close a KoboldCpp window, a stale state file may remain. The next stop/status
operation checks the PID and removes stale state when appropriate.

LIMITATIONS OF THIS FIRST VERSION
---------------------------------
- The scripts are authored for Windows PowerShell 5.1 and Windows 10/11.
- They have not been executed on the user's laptop. Validate the first launch locally.
- The initial profiles are not tuned per model.
- AnythingLLM is not registered as a launch module yet.
- Open WebUI is managed by the Local Chat Environment module using its existing Desktop-managed
  Python runtime; the Desktop shell itself is not used to start the server.
- Strata is not registered until its exact installation/runtime and model path are known.
- Reranker and embedding integration is deliberately not implemented in this starter package.

LOCAL CHAT ENVIRONMENT MODULE - VERSION 0.2.0
--------------------------------------------
The discovered module named "Local Chat Environment" coordinates the existing services:

- KoboldCpp API: 127.0.0.1:5001
- Open WebUI: 127.0.0.1:8080

Option 1 starts KoboldCpp if necessary, using the existing model selector in coordinator mode.
The coordinator suppresses KoboldCpp's own browser launch, checks the /v1/models endpoint,
starts Open WebUI through the same Desktop-managed Python runtime command that was tested
manually, checks /health, and then opens the browser.

Open WebUI uses the local embedding model path configured in Config\Launcher.json. Model
auto-update is disabled for the managed server process. If the configured embedding folder is
missing, the module refuses to start Open WebUI rather than triggering a new model download.

Open WebUI stdout/stderr are saved under Logs\OpenWebUI. Coordinator activity is saved under
Logs\ChatEnvironment. The module never stops an unrelated process occupying a configured port.
It only offers automatic shutdown for an Open WebUI process whose identity it can verify.

See Documentation\CHAT_ENVIRONMENT_SETUP.txt for the exact menu options and configuration.
