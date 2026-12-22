LOCALAI PIPELINE RUNNER UTF-8 PARSER HOTFIX v0.12.1
===================================================

PURPOSE
-------
Fixes the Windows PowerShell 5.1 parser failure in the v0.12.0 Pipeline Runner
Unicode context diagnostic. The original runner contains literal non-ASCII
characters in a UTF-8 file without a BOM. Windows PowerShell 5.1 can decode
that source through the active legacy code page, producing mojibake and a
parser error before the module loads.

The patched runner is ASCII-only. It constructs the Unicode diagnostic text
from explicit UTF-16 code points at runtime, so script decoding no longer
depends on the Windows code page. The diagnostic still sends the same German,
mathematical, Hebrew, Chinese and Korean test text. The two report strings
that displayed the plus/minus symbol now use ASCII '+/-'.

SCOPE
-----
Only this installed file is replaced:
  Launcher\Modules\PipelineRunner\run.ps1

No pipeline JSON, model profile, RAG index, benchmark result, Kestrel file,
or user data is modified. The installer accepts only the exact v0.12.0 runner
or the already-patched v0.12.1 runner. An unexpected file hash stops safely.
A timestamped backup is retained under Backups\PipelineRunnerUtf8Hotfix_v0.12.1.

INSTALL
-------
1. Close LocalAI, any active pipeline, and any manually launched KoboldCpp
   instance before replacing the runner.
2. Extract the complete ZIP into C:\LocalAI, preserving folders and allowing
   the root Apply_*.bat and Apply_*.ps1 files to sit beside Start_LocalAI.bat.
3. Optional preflight:
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\LocalAI\Apply_LocalAI_PipelineRunner_UTF8_Hotfix_v0.12.1.ps1 -PreflightOnly
4. Run:
   C:\LocalAI\Apply_LocalAI_PipelineRunner_UTF8_Hotfix_v0.12.1.bat
5. Restart LocalAI and select Pipeline Runner option 4 again.

The installer is idempotent. Running it again after a successful install
reports that v0.12.1 is already installed and changes nothing.

VALIDATION LIMIT
----------------
The package payload and hashes are verified. The source is ASCII-only and
static checks pass. This build environment does not have Windows PowerShell
5.1, so the installer and runner still require the user's Windows-side
preflight and module-load test. This is not a claimed runtime test.
