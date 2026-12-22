LOCALAI RAG LIBRARY PREPARATION v0.6.0
=====================================

PURPOSE
-------
This is the first safe RAG-library preparation stage. It scans the configured
read-only source library, writes a file inventory, and can extract supported
plain-text formats into document chunks with source-path provenance.
It does NOT modify source files and does NOT generate embeddings or perform
retrieval yet.

INSTALLATION
------------
1. Close the LocalAI main launcher.
2. Extract the complete update ZIP directly into C:\LocalAI, preserving folders.
3. Run Apply_RAGLibraryPreparation_v0.6.0.bat.
4. Restart Start_LocalAI.bat.
5. Select "RAG Library Preparation".

FIRST USE: INVENTORY ONLY
------------------------
1. Choose option 1: Scan source library.
2. Wait for the file inventory to finish. This reads filesystem metadata only;
   it does not open every document or hash large files.
3. Review:
   C:\RAG\_LocalAI\LibraryPrep\Inventory\source_inventory.csv
   (The actual output path follows Config\Launcher.json -> RagRoot.)
4. Choose option 3 to inspect counts.

SMALL INGESTION TEST
--------------------
1. Use the inventory CSV to identify one small .txt or .md file under
   C:\RAG\library - read only.
2. Choose option 2.
3. Enter its path relative to the read-only library root, for example:
   general data\some-small-reference.txt
   Use a real path from your inventory; the example is illustrative only.
4. Review the file count and size, then confirm ingestion.
5. Inspect the generated document manifest and JSONL chunk file under:
   C:\RAG\_LocalAI\LibraryPrep\Documents
   C:\RAG\_LocalAI\LibraryPrep\Chunks

For a folder, the module lists how many supported files it found and their total
size before asking for confirmation. Do not select the entire library for the
first test. The existing reference library is large; broad ingestion should wait
until chunk quality and embedding performance have been tested on a small sample.

READ-ONLY POLICY AND OUTPUT LOCATIONS
-------------------------------------
The source path comes from Config\Launcher.json -> RagRoot and
Config\RAG\SourceRegistry.json. The default source is:
  <RagRoot>\library - read only

The module only reads files below that source. All generated data is written to:
  <RagRoot>\_LocalAI\LibraryPrep\Inventory
  <RagRoot>\_LocalAI\LibraryPrep\Documents
  <RagRoot>\_LocalAI\LibraryPrep\Chunks
  <RagRoot>\_LocalAI\LibraryPrep\Logs

It does not write to prepared, shared - all llm, model output folders, or any
source-library folder. The output root is derived from RagRoot, so changing
RagRoot to E:\RAG later moves the working-data destination with it.

FORMATS IN v0.6.0
-----------------
Supported for text preparation:
  .txt .md .srt .vtt .csv .tsv .log .html .htm .jsonl

Deferred pending dedicated adapters:
  .json .pdf .docx .xlsx .pptx .zip .gz .zim

Important for FineWiki: large .json dumps are deliberately not loaded as a
single giant JSON object. Their exact structure must be inspected and a streaming
schema-aware adapter added before ingestion. The module inventories them and
marks them as requiring an adapter. It does not attempt to extract archives.

CHUNKING AND METADATA
--------------------
Default chunk target: 4,600 characters.
Default overlap: 700 characters.
The chunker prefers paragraph/line boundaries near the target. These are
character-based preparation chunks, not exact tokenizer-counted chunks. The
final RAG pipeline can retokenize/rechunk after the embedding backend is chosen.

Each document record preserves:
- stable document ID derived from source ID and relative source path;
- source ID, source name and relative source path;
- filename, extension, file size and last-write timestamp;
- ingestion time and chunker version;
- chunk count and generated chunk file path;
- embedding and retrieval status (currently NotGenerated / NotIndexed).

Each JSONL chunk preserves document ID, chunk number, approximate normalized
character offsets, character count and text. Original source files are not
copied or altered. File change detection currently uses relative path, size and
last-write timestamp, not a full content hash. This avoids rereading very large
files purely to calculate hashes. A future verification option can add hashing
for selected files.

EMBEDDINGS AND RETRIEVAL
-----------------------
The config records the planned local SentenceTransformers model path:
  C:\LocalAI\Models\Embeddings\bge-m3
and expected dense-vector dimension 1024. Embedding is deliberately disabled in
v0.6.0 until the BGE-M3 files are complete and the actual local load is verified.
MiniLM remains available in Open WebUI but is not silently substituted by this
custom ingestion module.

Next components:
1. Verify/load BGE-M3 locally and check output dimension.
2. Add a persistent vector store and lexical retrieval index.
3. Add query interpretation, language-aware retrieval and source filters.
4. Connect Qwen3-Reranker-4B as a specialist reranking stage after retrieval is
   validated.
5. Add model-powered evidence analysis and final-answer pipelines with explicit
   role-specific output-token budgets.

TROUBLESHOOTING
---------------
- If the module is not listed, check Launcher\Modules\RAGLibrary\module.json
  and refresh the main launcher.
- If no source folder is found, verify Config\Launcher.json -> RagRoot and
  Config\RAG\SourceRegistry.json -> Sources[0].Path.
- If a format appears as RequiresFormatAdapter, that is deliberate; no source
  data was modified.
- If ingestion fails, inspect:
  <RagRoot>\_LocalAI\LibraryPrep\Logs\rag-module-errors.log
  and Logs\RAG\library-preparation.log.
- If a document changes, run ingestion for that file/folder again. Unchanged
  files with the same relative path, size and timestamp are skipped.

ROLLBACK
--------
The installer backs up replaced files under:
  Backups\RAGLibraryPreparation_v0.6.0\<timestamp>
This update adds the RAG module and its config/engine files. It does not replace
KoboldCpp, Open WebUI, model profiles, generation profiles or pipeline scripts.
