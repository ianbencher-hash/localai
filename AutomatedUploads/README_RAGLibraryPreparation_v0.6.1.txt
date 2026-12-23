LOCALAI RAG LIBRARY PREPARATION v0.6.1
=====================================

This is a focused hotfix for the v0.6.0 RAG Library Preparation module.
It fixes full-path selection, makes failed path entries retryable without
leaving the operation, and adds a safe reset-and-rescan function.

INSTALLATION
------------
1. Close the LocalAI main launcher.
2. Extract the ZIP directly into C:\LocalAI, preserving directories.
3. Run Apply_RAGLibraryPreparation_v0.6.1.bat.
4. Restart Start_LocalAI.bat.
5. Open RAG Library Preparation.

The installer replaces only:
  Launcher\Engine\RAG\LibraryPrep.ps1
  Launcher\Modules\RAGLibrary\run.ps1

It does not replace Config\RAG\RAGConfig.json or SourceRegistry.json.
It backs up the two replaced scripts under:
  Backups\RAGLibraryPreparation_v0.6.1\<timestamp>\

PATH SELECTION FIX
------------------
Menu option 2 now accepts either:
- A full Windows path, e.g.
  C:\RAG\library - read only\notes\example.txt
- A path relative to the selected source folder, e.g.
  notes\example.txt
- A quoted path pasted from Explorer.
- A folder path, or . for the entire selected source folder.

The engine no longer joins an absolute path onto the source root. It resolves
the entered path first, then verifies that the result remains inside the
configured read-only source folder. Paths outside that folder are rejected.

If a path is invalid, the module reports the reason and asks whether to try
another path. It stays in the path-selection operation rather than forcing
the user back to the module menu. Q cancels path entry.

RESET AND RESCAN
----------------
A new menu option is available:
  7. Reset generated preparation data, back it up, and rescan source library

This operation requires typing RESET exactly.

It affects only the generated working folder:
  <RagRoot>\_LocalAI\LibraryPrep\

Before rebuilding, the current generated folder is moved to a timestamped
backup beside it:
  <RagRoot>\_LocalAI\Backups\LibraryPrep_<timestamp>\

The new active LibraryPrep folder is then recreated and a fresh source
inventory is generated. This clears the active derived inventory, document
manifest and chunk data, but preserves the complete previous generated state
in the backup. No source files are modified, moved, renamed or deleted.

Menu option 1 remains a non-destructive inventory refresh. It updates the
inventory while retaining any already-prepared document manifest and chunks.

SAFETY AND LIMITS
-----------------
- Source paths must be inside the configured RagRoot and marked ReadOnly.
- Absolute file/folder paths are accepted only when they resolve inside the
  selected source folder.
- Reset refuses to operate if the configured working folder resolves outside
  RagRoot or to RagRoot itself.
- If the backup move fails, the reset stops before creating a fresh working
  folder. Existing data is not deliberately deleted.
- This release still performs plain-text extraction only for formats enabled
  in RAGConfig.json. It does not yet create embedding vectors or a retrieval
  index.

TEST SUGGESTION
---------------
1. Open option 2 and enter a full path to a small .txt file under the source
   library. It should display the selected file and ask for ingestion consent.
2. Cancel with N to confirm that path resolution works without preparing it.
3. Test option 7 only when you are comfortable backing up and clearing the
   active generated preparation area. The old data is retained in its backup.

The scripts were inspected and statically checked in the build environment.
They were not executed under Windows PowerShell on the target computer.
