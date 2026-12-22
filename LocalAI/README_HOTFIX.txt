LOCALAI CHAT ENVIRONMENT HOTFIX v0.2.1
======================================

PURPOSE
-------
Fixes module discovery after applying LocalAI Chat Environment v0.2.0.
The v0.2.0 ChatEnvironment manifest omitted the optional RequiredPaths field.
The existing launcher accessed that field under PowerShell StrictMode and
skipped the module before it could appear in the menu.

INSTALL
-------
1. Close the LocalAI launcher. KoboldCpp and Open WebUI may remain running.
2. Extract this ZIP directly into C:\LocalAI.
3. Run Apply_ChatEnvironment_v0.2.1_Hotfix.bat.
4. Confirm the workspace path shown is C:\LocalAI and wait for success.
5. Start Start_LocalAI.bat. The Chat Environment module should now be listed.

WHAT CHANGES
------------
- Launcher\Core\Launcher.ps1: module discovery now safely handles optional
  manifest properties when running under StrictMode. This also prevents the
  same class of failure in future modules.
- Launcher\Modules\ChatEnvironment\module.json: explicitly declares an
  empty RequiredPaths list.

The hotfix does not change model profiles, model files, application binaries,
Open WebUI settings/database, Launcher.json, or the RAG library.
Existing target files are backed up under:
  Backups\ChatEnvironment_v0.2.1_Hotfix\<timestamp>\

If the module still does not appear, press R in the launcher to refresh module
 discovery, or close and restart the launcher. Check Logs\Launcher\launcher.log.
