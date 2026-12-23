LOCALAI RAG EMBEDDING AND INDEXING v0.7.1
=========================================

This is a maintenance update to RAG Embedding and Indexing v0.7.0. It strengthens
local BGE-M3 verification, checks available RAM and disk space before indexing,
adds a diagnostic menu option, and runs a tiny multilingual embedding smoke test.

INSTALLATION
------------
1. Close the LocalAI launcher.
2. Extract the ZIP directly into C:\LocalAI, preserving directories.
3. Run Apply_RAGEmbeddingIndex_v0.7.1.bat.
4. Restart Start_LocalAI.bat.
5. Open RAG Embedding and Indexing.

The installer checks exact required payload paths, not the total number of files in
the extracted folder. It merges new safety keys into your existing EmbeddingIndex.json
and preserves your selected model path, index location and Python runtime. It backs
up replaced files before installation.

FIRST TEST
----------
Close KoboldCpp and Open WebUI before the first model load. In the RAG module:

7. Show diagnostics (RAM, Python packages and model files)
1. Verify local BGE-M3 model and Python runtime
2. Generate or update dense vector index
3. Search the current vector index
4. Show embedding index status

Use option 7 first. It does not load BGE-M3. Option 1 then validates the local files,
the pinned model.safetensors SHA-256, package availability and six short multilingual
sample embeddings. Option 2 builds the index from your 23 prepared documents and
can resume after interruption. Option 3 searches the resulting dense index.

MODEL FILES
-----------
The model folder is expected at:
  C:\LocalAI\Models\Embeddings\bge-m3

The file model.safetensors must be the complete 2.27 GB BGE-M3 weights file. The
module checks its SHA-256 against:
  993b2248881724788dcab8c644a91dfd63584b6e5604ff2037cb5541e1e38e7e

Required file list and technical details are in:
  Documentation\RAG_EMBEDDING_INDEX_v0.7.1.txt

MEMORY
------
Indexing uses CPU only, batch size 1, and a minimum available-RAM preflight of
5 GiB by default. Close KoboldCpp and Open WebUI before indexing. The indexer runs
as a separate Python process; when it exits, its process-owned model memory is
released. Windows may retain file cache in its standby list. This is normal and
available for reuse; do not force-clear the cache.

The maximum sequence setting remains BGE-M3's documented 8192 tokens. Actual memory
consumption depends on each chunk's real token length. The current preparation
chunker produces 4600-character chunks.

GERMAN / CROSS-LANGUAGE TEST
----------------------------
The first 23 prepared documents do not contain a German source. To test cross-language
retrieval, put a short German .txt file inside your configured read-only library source,
run RAG Library Preparation to ingest it, then run option 2 again. Unchanged chunks
will be reused. Search the German document with an English query and the other way
around. The six-language smoke test in option 1 verifies model loading, not retrieval
quality.

NO NEW DEPENDENCIES
-------------------
Uses the existing Open WebUI Python runtime and its installed torch, numpy and
sentence-transformers packages. Offline loading is enforced. No packages are installed
and no Hugging Face download is initiated.
