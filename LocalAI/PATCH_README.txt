LOCALAI LAUNCHER v0.1.1 - STARTUP PATH FIX
==========================================

This is a small patch for v0.1. It replaces only:
  Start_LocalAI.bat
  Launcher\Core\Launcher.ps1

INSTALL
-------
1. Close the launcher if it is still open.
2. Extract this ZIP directly into C:\LocalAI.
3. Allow the two files to be replaced.
4. Run C:\LocalAI\Start_LocalAI.bat again.

No model files, profiles, model catalogues, application files, RAG data or other
configuration files are changed.

CAUSE
-----
The original BAT passed %~dp0 (a directory path ending in a backslash) as a
quoted -WorkspaceRoot argument to powershell.exe. Windows command-line quote
parsing can interpret the trailing backslash as escaping the closing quote,
leaving an illegal quote character in the value supplied to GetFullPath.

FIX
---
The updated BAT passes only the PowerShell script path. Launcher.ps1 derives
the workspace root from its own location (Launcher\Core\..\..). This avoids
passing a trailing-backslash directory argument through the command line.

The launcher is still designed for C:\LocalAI. No other settings are changed.
