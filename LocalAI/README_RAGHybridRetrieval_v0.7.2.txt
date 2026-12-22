LOCALAI RAG HYBRID RETRIEVAL v0.7.2
===================================

WHAT THIS UPDATE ADDS
---------------------
- SQLite FTS5 lexical indexing over existing prepared/indexed chunk text.
- Hybrid search combining BGE-M3 dense similarity and lexical BM25 rankings.
- Reciprocal-rank fusion (RRF), preserving source paths and chunk identifiers.
- Optional JSON retrieval packets saved inside the generated RAG working folder.
- Lower CPU pressure defaults for future indexing runs.

IMPORTANT: THIS DOES NOT RE-EMBED YOUR DOCUMENTS.
If the v0.7.1 dense index has completed, its existing vectors are reused.
The lexical index is built from text already stored in the SQLite database.

INSTALLATION
------------
1. Let any currently running v0.7.1 indexing operation finish. Do not stop it just to install this update.
2. Close the LocalAI launcher.
3. Extract the ZIP directly into C:\LocalAI, preserving directories.
4. Run Apply_RAGHybridRetrieval_v0.7.2.bat.
5. Restart Start_LocalAI.bat.

FIRST USE
---------
1. Open RAG Embedding and Indexing.
2. Choose option 4 to inspect current dense/lexical index status.
3. Choose option 8: Build/rebuild lexical FTS5 index. This does not load BGE-M3.
4. Choose option 3: Hybrid search.
5. Use a short natural-language query and save the retrieval packet when prompted.

OPTION 3 REQUIRES BOTH A COMPLETE DENSE INDEX AND A COMPLETE FTS5 LEXICAL INDEX.
Option 9 is dense-only BGE-M3 search, useful for comparing results against hybrid ranking.

CPU / HEAT
----------
The update migrates the unchanged v0.7.1 default TorchThreads=4 to TorchThreads=2.
It adds TorchInteropThreads=1 and InterBatchDelayMs=150. This reduces concurrency and
yields between one-chunk batches. It will make indexing slower. Set TorchThreads=1
and/or InterBatchDelayMs=300-500 in Config\RAG\EmbeddingIndex.json for a cooler,
slower run. These values apply to future Python processes, not a process already running.
The current indexing process keeps the settings it loaded at startup.

HYBRID SEARCH
-------------
Dense candidates come from BGE-M3 normalized vectors. Lexical candidates come from
SQLite FTS5 unicode61 tokenization with diacritic normalization. The two ranked lists
are combined with reciprocal-rank fusion. DenseWeight, LexicalWeight and the RRF
constant can be edited in Config\RAG\EmbeddingIndex.json. This is a retrieval
combination, not a truth score. The displayed RRF score is not a probability.

RETRIEVAL PACKETS
-----------------
When requested during hybrid search, a JSON file is created under:
  <RagRoot>\_LocalAI\LibraryPrep\Retrieval\retrieval_<timestamp>.json
It contains query, model fingerprint, retrieval mode, ranks, scores, chunk IDs, source
paths and full selected chunk text. This is intended as a future pipeline evidence input.
It does not modify source documents.

RERANKER
--------
Qwen3-Reranker is intentionally not activated in this release. Its GGUF-specific
input format and scoring behavior should be tested against the exact downloaded file
before integration. The output of this version is the candidate list for that next stage.

VALIDATION / LIMITATIONS
------------------------
The installer checks exact required payload paths and backs up replaced scripts.
It preserves the user's RagRoot, ModelPath, IndexDirectory and PythonExecutable.
The update has been checked with SQLite FTS5 synthetic tests and Python syntax tests.
Actual BGE-M3 inference and Windows PowerShell installation must be verified locally.
