LOCALAI RAG EMBEDDING AND INDEXING v0.7.0
=========================================

PURPOSE
-------
This module takes the prepared documents and JSONL chunks produced by RAG Library
Preparation v0.6.1 and creates a persistent local dense-vector index using BGE-M3.
It is the next stage after the successful result:
  Ingested: 23; unchanged: 0; failed: 0

It does NOT send the library contents to a chat LLM. BGE-M3 is an embedding model:
it converts each prepared chunk into a normalized 1024-dimensional vector.

INSTALLATION
------------
1. Close the LocalAI main launcher. KoboldCpp and Open WebUI can remain running,
   although both should be closed before the first large indexing run to reduce RAM use.
2. Extract the complete ZIP directly into C:\LocalAI, preserving directories.
3. Run Apply_RAGEmbeddingIndex_v0.7.0.bat.
4. Restart Start_LocalAI.bat.
5. Select the automatically discovered module:
   "RAG Embedding and Indexing".

MODEL LOCATION AND RUNTIME
--------------------------
Default model directory:
  C:\LocalAI\Models\Embeddings\bge-m3

Expected key files:
  model.safetensors
  config.json
  modules.json
  tokenizer.json
  tokenizer_config.json
  sentencepiece.bpe.model
  1_Pooling\config.json

Python runtime defaults to the one already used by Open WebUI Desktop:
  %APPDATA%\open-webui\python\python.exe

No new Python runtime or packages are installed. The module uses the existing
SentenceTransformers, PyTorch and NumPy installation. It forces CPU inference to
avoid competing with KoboldCpp's Vulkan use of the RX 6600M. If the Python runtime
is not found, set PythonExecutable in Config\RAG\EmbeddingIndex.json.

FIRST TEST
----------
When BGE-M3 downloads are complete:
1. Close KoboldCpp and Open WebUI to free memory.
2. Open RAG Embedding and Indexing.
3. Run option 1, Verify local BGE-M3 model and Python runtime.
4. Only after verification succeeds, run option 2 to generate/update the index.
5. When indexing completes, try option 3 with a natural-language query.

If model verification reports missing files, compare the exact filenames and
subfolder layout above. The program is forced into offline mode and will not fetch
missing files from Hugging Face.

INDEX BEHAVIOUR
---------------
- Reads Documents\documents.json and the per-document Chunks\*.jsonl files.
- Source library files and prepared chunk files are read-only inputs.
- Stores text, source metadata and normalized float32 vectors in SQLite.
- Default batch size is 1; commits after at most 16 processed chunks.
- Interrupted runs can resume. Unchanged chunks are skipped only when both their
  text hash and the embedding-model fingerprint match.
- Stale chunks are removed only after a complete successful pass through the
  current document manifest.
- The model fingerprint includes SHA-256 hashes of the principal weights and
  required configuration/tokenizer files. Vectors from different model revisions
  are never silently mixed.
- Device defaults to CPU, maximum sequence length 8192, PyTorch threads 6.

OUTPUT
------
Default output:
  C:\RAG\_LocalAI\LibraryPrep\Indexes\BGE-M3-Dense\dense_index.sqlite3

Other files in that folder include a cached model fingerprint. Run reports are
written to:
  C:\RAG\_LocalAI\LibraryPrep\Logs\embedding_run_*.json

The actual path follows the configured RagRoot and WorkingFolderName settings;
these examples assume RagRoot is C:\RAG.

IMPORTANT LIMITS
----------------
This release creates and tests a DENSE vector index only. It does not yet implement
BM25/hybrid retrieval, BGE-M3 sparse lexical weights, ColBERT multi-vector search,
or Qwen3-Reranker. Those are separate next stages.

BGE-M3 supports dense, sparse and multi-vector retrieval. Its official model card
recommends hybrid retrieval followed by reranking. The current module uses the
SentenceTransformers dense interface and does not install FlagEmbedding. Sparse
and ColBERT outputs will be added only with an explicit backend/dependency plan.

If the embedding model is changed or its weights are replaced, do not point it at
an existing index. The fingerprint guard will refuse to mix incompatible vectors.
Back up or rename the old index directory before deliberately rebuilding it.

CONFIGURATION
-------------
Edit:
  C:\LocalAI\Config\RAG\EmbeddingIndex.json

Key settings:
- ModelPath: local BGE-M3 folder.
- PythonExecutable: empty means use the existing Open WebUI Desktop Python.
- BatchSize: 1-4; keep 1 initially for 16 GB RAM.
- MaxSequenceLength: 8192, BGE-M3's documented maximum.
- TorchThreads: 6.
- Device: cpu.

The installer preserves an existing EmbeddingIndex.json rather than overwriting
user changes.

TESTING STATUS
--------------
Python syntax compilation, JSON validation, SQLite schema/operations, archive
contents and installer markers were checked in the build environment. The actual
SentenceTransformers model load and Windows PowerShell execution must be tested
on the target machine, because its installed package versions and downloaded model
files are local to that installation.
