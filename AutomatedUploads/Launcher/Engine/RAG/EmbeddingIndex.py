#!/usr/bin/env python3
"""LocalAI RAG dense embedding indexer/searcher. Python 3.10+; uses installed SentenceTransformers runtime."""
from __future__ import annotations
import argparse
import hashlib
import inspect
import json
import os
import re
import sqlite3
import struct
import sys
import shutil
import ctypes
import time
import uuid
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Iterable

APP_VERSION = "0.7.3"
RESOURCE_POLICY_CACHE: dict[str, Any] | None = None


def get_compute_settings(task: str = "RAGEmbedding") -> dict[str, Any]:
    """Load the central LocalAI CPU policy; conservative defaults if absent."""
    global RESOURCE_POLICY_CACHE
    engine_root = Path(__file__).resolve().parents[1]
    compute_dir = engine_root / "Compute"
    if str(compute_dir) not in sys.path:
        sys.path.insert(0, str(compute_dir))
    try:
        from ResourcePolicy import task_settings
        return task_settings(task)
    except Exception as exc:
        log(f"WARNING: central compute policy unavailable ({exc}); using one CPU thread and a 1000 ms yield.")
        return {"TorchThreads": 1, "TorchInteropThreads": 1, "BatchSize": 1, "InterBatchDelayMs": 1000, "ProcessPriority": "BelowNormal"}


def apply_compute_policy(task: str = "RAGEmbedding") -> dict[str, Any]:
    engine_root = Path(__file__).resolve().parents[1]
    compute_dir = engine_root / "Compute"
    if str(compute_dir) not in sys.path:
        sys.path.insert(0, str(compute_dir))
    try:
        from ResourcePolicy import apply_python_task
        return apply_python_task(task, logger=log)
    except Exception as exc:
        log(f"WARNING: could not fully apply central compute policy: {exc}")
        return get_compute_settings(task)


def utc_now() -> str:
    return datetime.now(timezone.utc).isoformat()


def log(message: str) -> None:
    print(f"[{datetime.now().strftime('%Y-%m-%d %H:%M:%S')}] {message}", flush=True)


def read_json(path: Path) -> dict[str, Any]:
    with path.open("r", encoding="utf-8-sig") as f:
        value = json.load(f)
    if not isinstance(value, dict):
        raise RuntimeError(f"Expected a JSON object: {path}")
    return value


def write_json_atomic(path: Path, value: Any) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(path.suffix + ".tmp")
    with tmp.open("w", encoding="utf-8") as f:
        json.dump(value, f, ensure_ascii=False, indent=2)
        f.write("\n")
    os.replace(tmp, path)


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as f:
        while True:
            block = f.read(8 * 1024 * 1024)
            if not block:
                break
            digest.update(block)
    return digest.hexdigest()


def sha256_text(text: str) -> str:
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def is_inside(parent: Path, child: Path) -> bool:
    try:
        child.resolve().relative_to(parent.resolve())
        return True
    except ValueError:
        return False


def resolve_config(args: argparse.Namespace) -> tuple[dict[str, Any], dict[str, Any], Path, Path, Path]:
    rag_cfg = read_json(Path(args.rag_config))
    index_cfg = read_json(Path(args.index_config))
    rag_root = Path(args.rag_root).expanduser().resolve()
    working_root = (rag_root / str(rag_cfg["WorkingFolderName"])).resolve()
    manifest = working_root / "Documents" / "documents.json"
    index_dir = (working_root / str(index_cfg["IndexDirectory"])).resolve()
    if not is_inside(working_root, index_dir):
        raise RuntimeError(f"IndexDirectory must remain inside the generated RAG working folder: {index_dir}")
    return rag_cfg, index_cfg, rag_root, working_root, manifest


def model_files(model_path: Path) -> list[Path]:
    # These are the model, tokenizer and SentenceTransformers component files
    # required for a fully local, offline BGE-M3 load.
    required = [
        model_path / "model.safetensors",
        model_path / "config.json",
        model_path / "config_sentence_transformers.json",
        model_path / "sentence_bert_config.json",
        model_path / "modules.json",
        model_path / "tokenizer.json",
        model_path / "tokenizer_config.json",
        model_path / "special_tokens_map.json",
        model_path / "sentencepiece.bpe.model",
        model_path / "1_Pooling" / "config.json",
    ]
    missing = [str(p) for p in required if not p.is_file()]
    if missing:
        raise RuntimeError("Local BGE-M3 folder is incomplete. Missing required files:\n  " + "\n  ".join(missing))
    return required


def available_memory_gb() -> tuple[float | None, float | None]:
    """Return (available, total) physical RAM in GiB without an extra dependency."""
    if os.name == "nt":
        class MEMORYSTATUSEX(ctypes.Structure):
            _fields_ = [
                ("dwLength", ctypes.c_ulong), ("dwMemoryLoad", ctypes.c_ulong),
                ("ullTotalPhys", ctypes.c_ulonglong), ("ullAvailPhys", ctypes.c_ulonglong),
                ("ullTotalPageFile", ctypes.c_ulonglong), ("ullAvailPageFile", ctypes.c_ulonglong),
                ("ullTotalVirtual", ctypes.c_ulonglong), ("ullAvailVirtual", ctypes.c_ulonglong),
                ("ullAvailExtendedVirtual", ctypes.c_ulonglong),
            ]
        status = MEMORYSTATUSEX()
        status.dwLength = ctypes.sizeof(MEMORYSTATUSEX)
        if ctypes.windll.kernel32.GlobalMemoryStatusEx(ctypes.byref(status)):
            gib = float(1024 ** 3)
            return status.ullAvailPhys / gib, status.ullTotalPhys / gib
    try:
        pages = os.sysconf("SC_AVPHYS_PAGES")
        page_size = os.sysconf("SC_PAGE_SIZE")
        total_pages = os.sysconf("SC_PHYS_PAGES")
        gib = float(1024 ** 3)
        return (pages * page_size) / gib, (total_pages * page_size) / gib
    except (AttributeError, OSError, ValueError):
        return None, None


def check_memory_headroom(index_cfg: dict[str, Any]) -> None:
    available, total = available_memory_gb()
    if available is None:
        log("Physical RAM availability could not be queried; continuing without an automatic RAM gate.")
        return
    minimum = float(index_cfg.get("MinimumAvailableRAMGB", 5.0))
    log(f"Physical RAM available: {available:.2f} GiB / {total:.2f} GiB; minimum configured headroom: {minimum:.2f} GiB")
    if available < minimum:
        raise RuntimeError(
            f"Only {available:.2f} GiB physical RAM is available; BGE-M3 preflight requires at least {minimum:.2f} GiB. "
            "Close KoboldCpp, Open WebUI and other memory-heavy applications, then retry. "
            "No model was loaded and no index rows were changed."
        )


def check_index_disk_space(working_root: Path, documents: list[dict[str, Any]], total_chunks: int, index_dir: Path, dimensions: int) -> None:
    source_bytes = 0
    seen: set[Path] = set()
    for doc in documents:
        rel_chunk = str(doc.get("ChunkFile", "")).strip()
        if not rel_chunk:
            continue
        chunk_path = (working_root / rel_chunk).resolve()
        if not is_inside(working_root, chunk_path):
            raise RuntimeError(f"ChunkFile escapes the generated working folder: {rel_chunk}")
        if chunk_path not in seen and chunk_path.is_file():
            source_bytes += chunk_path.stat().st_size
            seen.add(chunk_path)
    vector_bytes = total_chunks * dimensions * 4
    # Include source text, float32 vectors, SQLite/index overhead and a 512 MiB reserve.
    estimated = int((source_bytes + vector_bytes) * 1.30 + 512 * 1024 * 1024)
    free = shutil.disk_usage(index_dir).free
    log(f"Estimated index space: {estimated / (1024**3):.2f} GiB; free on index volume: {free / (1024**3):.2f} GiB")
    if free < estimated:
        raise RuntimeError(
            f"Insufficient free disk space for a cautious index estimate. Estimated need: {estimated / (1024**3):.2f} GiB; "
            f"available: {free / (1024**3):.2f} GiB. No indexing started."
        )


def model_fingerprint(model_path: Path, index_dir: Path, expected_weights_hash: str = "") -> str:
    """Hash weights/config once; reuse hash only while file size and mtime remain unchanged."""
    files = model_files(model_path)
    cache_path = index_dir / "model_fingerprint_cache.json"
    cached: dict[str, Any] = {}
    if cache_path.is_file():
        try:
            cached = read_json(cache_path)
        except Exception:
            cached = {}
    entries = []
    changed = False
    old_entries = {str(x.get("relative_path")): x for x in cached.get("files", []) if isinstance(x, dict)}
    for p in files:
        st = p.stat()
        rel = str(p.relative_to(model_path)).replace("\\", "/")
        old = old_entries.get(rel, {})
        if old.get("size") == st.st_size and old.get("mtime_ns") == st.st_mtime_ns and old.get("sha256"):
            sha = str(old["sha256"])
        else:
            log(f"Fingerprinting model file: {rel} ({st.st_size:,} bytes)")
            sha = sha256_file(p)
            changed = True
        entries.append({"relative_path": rel, "size": st.st_size, "mtime_ns": st.st_mtime_ns, "sha256": sha})
    canonical = json.dumps(entries, sort_keys=True, separators=(",", ":")).encode("utf-8")
    fingerprint = hashlib.sha256(canonical).hexdigest()
    if changed or cached.get("fingerprint") != fingerprint:
        write_json_atomic(cache_path, {"model_id": "BAAI/bge-m3", "fingerprint": fingerprint, "files": entries, "verified_at_utc": utc_now()})
    expected_weights_hash = str(expected_weights_hash or os.environ.get("LOCALAI_BGE_M3_EXPECTED_SHA256", "")).strip().lower()
    if expected_weights_hash:
        actual = next((str(x.get("sha256", "")).lower() for x in entries if x.get("relative_path") == "model.safetensors"), "")
        if actual != expected_weights_hash:
            raise RuntimeError(
                "BGE-M3 model.safetensors SHA-256 does not match the pinned expected value. "
                f"Expected {expected_weights_hash}; got {actual}. The file may be incomplete or from a different revision."
            )
    return fingerprint


def load_model(model_path: Path, index_cfg: dict[str, Any]):
    # Enforce offline operation: a missing local file must fail, never trigger a Hub download.
    if bool(index_cfg.get("UseLocalFilesOnly", True)):
        os.environ["HF_HUB_OFFLINE"] = "1"
        os.environ["TRANSFORMERS_OFFLINE"] = "1"
        os.environ["HF_DATASETS_OFFLINE"] = "1"
    # Apply the centrally managed conservative policy before importing torch/numpy.
    # This overrides stale per-tool values (for example a legacy TorchThreads=6).
    policy = apply_compute_policy("RAGEmbedding")
    thread_count = max(1, min(2, int(policy.get("TorchThreads", 1))))
    try:
        import numpy as np
        import torch
        from sentence_transformers import SentenceTransformer
    except Exception as exc:
        raise RuntimeError(
            "The Open WebUI Python environment does not expose the required packages "
            "(sentence-transformers, torch, numpy). No packages were installed. "
            f"Import error: {exc}"
        ) from exc
    try:
        torch.set_num_threads(thread_count)
        try:
            torch.set_num_interop_threads(max(1, min(1, int(policy.get("TorchInteropThreads", 1)))))
        except Exception:
            pass
    except Exception:
        pass
    requested_device = str(index_cfg.get("Device", "cpu")).strip().lower()
    if requested_device != "cpu":
        raise RuntimeError("This BGE-M3 integration is intentionally CPU-only to protect the RX 6600M VRAM budget. Set Device to 'cpu' in EmbeddingIndex.json.")
    kwargs: dict[str, Any] = {"device": "cpu"}
    try:
        params = inspect.signature(SentenceTransformer.__init__).parameters
        if "local_files_only" in params and bool(index_cfg.get("UseLocalFilesOnly", True)):
            kwargs["local_files_only"] = True
        if "trust_remote_code" in params:
            kwargs["trust_remote_code"] = False
    except Exception:
        pass
    log(f"Loading local SentenceTransformer model: {model_path}")
    try:
        model = SentenceTransformer(str(model_path), **kwargs)
        model.eval()
    except Exception as exc:
        raise RuntimeError(
            "SentenceTransformer could not load the local BGE-M3 folder. "
            "Check model.safetensors, tokenizer files and 1_Pooling/config.json. "
            "The process was configured for offline loading and should not download anything. "
            f"Loader error: {exc}"
        ) from exc
    requested_max = int(index_cfg.get("MaxSequenceLength", 8192))
    if requested_max < 128 or requested_max > 8192:
        raise RuntimeError("MaxSequenceLength must be between 128 and BGE-M3's documented 8192-token maximum.")
    try:
        model.max_seq_length = requested_max
    except Exception as exc:
        raise RuntimeError(f"Could not set SentenceTransformer max_seq_length={requested_max}: {exc}") from exc
    return model, np


def connect_db(db_path: Path) -> sqlite3.Connection:
    db_path.parent.mkdir(parents=True, exist_ok=True)
    conn = sqlite3.connect(str(db_path), timeout=60)
    conn.execute("PRAGMA journal_mode=WAL")
    conn.execute("PRAGMA synchronous=NORMAL")
    conn.execute("PRAGMA temp_store=MEMORY")
    conn.executescript("""
        CREATE TABLE IF NOT EXISTS index_meta (
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL
        );
        CREATE TABLE IF NOT EXISTS chunks (
            chunk_id TEXT PRIMARY KEY,
            document_id TEXT NOT NULL,
            source_id TEXT,
            source_name TEXT,
            source_relative_path TEXT,
            filename TEXT,
            chunk_index INTEGER,
            text_hash TEXT NOT NULL,
            text TEXT NOT NULL,
            vector BLOB NOT NULL,
            vector_dimensions INTEGER NOT NULL,
            last_seen_run TEXT NOT NULL,
            embedded_at_utc TEXT NOT NULL
        );
        CREATE INDEX IF NOT EXISTS idx_chunks_document_id ON chunks(document_id);
        CREATE INDEX IF NOT EXISTS idx_chunks_source_id ON chunks(source_id);
    """)
    return conn


def get_meta(conn: sqlite3.Connection, key: str) -> str | None:
    row = conn.execute("SELECT value FROM index_meta WHERE key=?", (key,)).fetchone()
    return str(row[0]) if row else None


def set_meta(conn: sqlite3.Connection, key: str, value: Any) -> None:
    conn.execute("INSERT INTO index_meta(key,value) VALUES(?,?) ON CONFLICT(key) DO UPDATE SET value=excluded.value", (key, str(value)))


def validate_index_identity(conn: sqlite3.Connection, model_fp: str, model_path: Path, expected_dim: int) -> None:
    existing_fp = get_meta(conn, "model_fingerprint")
    if existing_fp and existing_fp != model_fp:
        raise RuntimeError(
            "The existing index was created with a different embedding-model fingerprint. "
            "This runner will not mix vectors from different model revisions. "
            "Back up or rename the old index directory before creating a new index."
        )
    existing_dim = get_meta(conn, "vector_dimensions")
    if existing_dim and int(existing_dim) != expected_dim:
        raise RuntimeError(f"Index dimension mismatch: existing={existing_dim}, configured={expected_dim}.")
    set_meta(conn, "model_id", "BAAI/bge-m3")
    set_meta(conn, "model_path", str(model_path))
    set_meta(conn, "model_fingerprint", model_fp)
    set_meta(conn, "vector_dimensions", expected_dim)
    set_meta(conn, "vector_normalized", "true")
    set_meta(conn, "schema_version", 1)


def iter_doc_chunks(working_root: Path, documents: list[dict[str, Any]]) -> Iterable[tuple[dict[str, Any], dict[str, Any]]]:
    for doc in documents:
        rel_chunk = str(doc.get("ChunkFile", "")).strip()
        if not rel_chunk:
            raise RuntimeError(f"Document {doc.get('DocumentId', '<unknown>')} has no ChunkFile entry.")
        chunk_path = (working_root / rel_chunk).resolve()
        if not is_inside(working_root, chunk_path):
            raise RuntimeError(f"ChunkFile escapes the generated working folder: {rel_chunk}")
        if not chunk_path.is_file():
            raise RuntimeError(f"Prepared chunk file is missing: {chunk_path}")
        with chunk_path.open("r", encoding="utf-8-sig") as f:
            for line_no, line in enumerate(f, start=1):
                if not line.strip():
                    continue
                try:
                    chunk = json.loads(line)
                except json.JSONDecodeError as exc:
                    raise RuntimeError(f"Invalid JSONL in {chunk_path}, line {line_no}: {exc}") from exc
                if not isinstance(chunk, dict) or not chunk.get("ChunkId") or not isinstance(chunk.get("Text"), str):
                    raise RuntimeError(f"Invalid chunk record in {chunk_path}, line {line_no}: ChunkId and Text are required.")
                yield doc, chunk


def count_chunks(working_root: Path, documents: list[dict[str, Any]]) -> int:
    count = 0
    for _doc, _chunk in iter_doc_chunks(working_root, documents):
        count += 1
    return count


def index_library(args: argparse.Namespace) -> int:
    rag_cfg, cfg, _rag_root, working_root, manifest = resolve_config(args)
    if not manifest.is_file():
        raise RuntimeError(f"Prepared document manifest not found: {manifest}. Run RAG Library Preparation first.")
    manifest_data = read_json(manifest)
    documents = manifest_data.get("Documents")
    if not isinstance(documents, list) or not documents:
        raise RuntimeError("The document manifest contains no prepared documents.")
    model_path = Path(str(cfg["ModelPath"])).expanduser().resolve()
    index_dir = (working_root / str(cfg["IndexDirectory"])).resolve()
    if not is_inside(working_root, index_dir):
        raise RuntimeError("Configured index directory must be inside the generated RAG working folder.")
    index_dir.mkdir(parents=True, exist_ok=True)
    db_path = index_dir / "dense_index.sqlite3"
    expected_dim = int(cfg.get("ExpectedDimensions", 1024))
    compute_policy = get_compute_settings("RAGEmbedding")
    configured_batch_size = int(cfg.get("BatchSize", 1))
    batch_size = min(configured_batch_size, max(1, int(compute_policy.get("BatchSize", 1))))
    commit_every = max(1, int(cfg.get("CommitEveryChunks", 16)))
    if batch_size < 1 or batch_size > 4:
        raise RuntimeError("BatchSize must be between 1 and 4 for this 16 GB RAM configuration.")
    if expected_dim != 1024:
        raise RuntimeError("This BGE-M3 profile expects 1024-dimensional dense vectors.")
    model_files(model_path)
    check_memory_headroom(cfg)
    model_fp = model_fingerprint(model_path, index_dir, str(cfg.get("ExpectedModelWeightsSha256", "")))
    total_chunks = count_chunks(working_root, documents)
    if total_chunks < 1:
        raise RuntimeError("The prepared document manifest contains no chunks.")
    log(f"Prepared documents: {len(documents)}; chunks: {total_chunks}")
    check_index_disk_space(working_root, documents, total_chunks, index_dir, expected_dim)
    model, np = load_model(model_path, cfg)
    actual_dim = int(model.get_sentence_embedding_dimension())
    if actual_dim != expected_dim:
        raise RuntimeError(f"Loaded model dimension mismatch: expected {expected_dim}, got {actual_dim}.")
    conn = connect_db(db_path)
    run_id = str(uuid.uuid4())
    indexed = 0
    skipped = 0
    processed = 0
    batch: list[tuple[dict[str, Any], dict[str, Any], str]] = []
    try:
        validate_index_identity(conn, model_fp, model_path, expected_dim)
        set_meta(conn, "last_run_status", "running")
        set_meta(conn, "last_run_id", run_id)
        conn.commit()
        def flush_batch() -> None:
            nonlocal indexed, skipped, processed, batch
            if not batch:
                return
            # Encode only records that need new or refreshed vectors.
            texts = [item[1]["Text"] for item in batch]
            vectors = model.encode(
                texts,
                batch_size=batch_size,
                convert_to_numpy=True,
                normalize_embeddings=True,
                show_progress_bar=False,
            )
            vectors = np.asarray(vectors, dtype=np.float32)
            if vectors.ndim == 1:
                vectors = vectors.reshape(1, -1)
            if vectors.shape != (len(batch), expected_dim):
                raise RuntimeError(f"Unexpected embedding output shape: {vectors.shape}; expected ({len(batch)}, {expected_dim}).")
            for (doc, chunk, text_hash), vector in zip(batch, vectors):
                doc_id = str(chunk.get("DocumentId") or doc.get("DocumentId"))
                chunk_id = str(chunk["ChunkId"])
                blob = vector.astype("<f4", copy=False).tobytes()
                conn.execute("""
                    INSERT INTO chunks(chunk_id,document_id,source_id,source_name,source_relative_path,filename,chunk_index,text_hash,text,vector,vector_dimensions,last_seen_run,embedded_at_utc)
                    VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?)
                    ON CONFLICT(chunk_id) DO UPDATE SET
                      document_id=excluded.document_id,source_id=excluded.source_id,source_name=excluded.source_name,
                      source_relative_path=excluded.source_relative_path,filename=excluded.filename,chunk_index=excluded.chunk_index,
                      text_hash=excluded.text_hash,text=excluded.text,vector=excluded.vector,vector_dimensions=excluded.vector_dimensions,
                      last_seen_run=excluded.last_seen_run,embedded_at_utc=excluded.embedded_at_utc
                """, (
                    chunk_id, doc_id, str(doc.get("SourceId", "")), str(doc.get("SourceName", "")),
                    str(doc.get("SourceRelativePath", "")), str(doc.get("FileName", "")), int(chunk.get("ChunkIndex", 0)),
                    text_hash, chunk["Text"], sqlite3.Binary(blob), expected_dim, run_id, utc_now()
                ))
                indexed += 1
                processed += 1
            conn.commit()
            log(f"Embedded {processed}/{total_chunks} chunks; newly embedded or updated in this run: {indexed}; unchanged: {skipped}")
            batch = []
            delay_ms = max(0, min(5000, int(compute_policy.get("InterBatchDelayMs", 1000))))
            if delay_ms:
                time.sleep(delay_ms / 1000.0)
        for doc, chunk in iter_doc_chunks(working_root, documents):
            chunk_id = str(chunk["ChunkId"])
            text_hash = sha256_text(chunk["Text"])
            row = conn.execute("SELECT text_hash,vector_dimensions FROM chunks WHERE chunk_id=?", (chunk_id,)).fetchone()
            if row and row[0] == text_hash and int(row[1]) == expected_dim:
                conn.execute("UPDATE chunks SET last_seen_run=? WHERE chunk_id=?", (run_id, chunk_id))
                skipped += 1
                processed += 1
                if processed % commit_every == 0:
                    conn.commit()
                    log(f"Checked {processed}/{total_chunks} chunks; unchanged vectors reused: {skipped}")
                continue
            batch.append((doc, chunk, text_hash))
            if len(batch) >= batch_size:
                flush_batch()
        flush_batch()
        # Prune removed chunks only after every current source chunk was read and processed successfully.
        removed = conn.execute("DELETE FROM chunks WHERE last_seen_run<>?", (run_id,)).rowcount
        conn.commit()
        count = int(conn.execute("SELECT COUNT(*) FROM chunks").fetchone()[0])
        set_meta(conn, "last_run_status", "complete")
        set_meta(conn, "last_run_completed_utc", utc_now())
        set_meta(conn, "chunk_count", count)
        set_meta(conn, "document_count", len(documents))
        set_meta(conn, "last_run_indexed", indexed)
        set_meta(conn, "last_run_unchanged", skipped)
        set_meta(conn, "last_run_removed", removed)
        conn.commit()
        report = {
            "CompletedAtUtc": utc_now(), "RunId": run_id, "ModelId": "BAAI/bge-m3",
            "ModelFingerprint": model_fp, "VectorDimensions": expected_dim,
            "Documents": len(documents), "ChunksInManifest": total_chunks,
            "EmbeddedOrUpdated": indexed, "ReusedUnchanged": skipped, "RemovedStale": removed,
            "IndexPath": str(db_path), "Device": str(cfg.get("Device", "cpu")),
            "BatchSize": batch_size, "MaxSequenceLength": int(cfg.get("MaxSequenceLength", 8192)),
        }
        write_json_atomic(working_root / "Logs" / f"embedding_run_{datetime.now().strftime('%Y%m%d_%H%M%S')}.json", report)
        log(f"Index complete. Documents={len(documents)}; chunks={count}; embedded/updated={indexed}; unchanged={skipped}; removed stale={removed}")
        log(f"SQLite index: {db_path}")
        return 0
    except Exception:
        try:
            set_meta(conn, "last_run_status", "interrupted_or_failed")
            set_meta(conn, "last_run_error_utc", utc_now())
            conn.commit()
        except Exception:
            pass
        raise
    finally:
        conn.close()


def status(args: argparse.Namespace) -> int:
    _rag_cfg, cfg, _rag_root, working_root, manifest = resolve_config(args)
    index_dir = (working_root / str(cfg["IndexDirectory"])).resolve()
    if not is_inside(working_root, index_dir):
        raise RuntimeError("Configured index directory must remain inside the generated RAG working folder.")
    db_path = index_dir / "dense_index.sqlite3"
    print(f"Prepared manifest: {manifest}")
    print(f"Index database:    {db_path}")
    print(f"Configured model:  {cfg.get('ModelId', 'BAAI/bge-m3')}")
    print(f"Model path:        {cfg.get('ModelPath')}")
    if not manifest.is_file():
        print("Prepared documents: not found")
    else:
        db = read_json(manifest)
        print(f"Prepared documents: {db.get('DocumentCount', 0)}; chunks: {db.get('ChunkCount', 0)}")
    if not db_path.is_file():
        print("Dense index:       not generated")
        return 0
    conn = connect_db(db_path)
    try:
        count = int(conn.execute("SELECT COUNT(*) FROM chunks").fetchone()[0])
        print(f"Indexed chunks:    {count}")
        for key in ("last_run_status", "last_run_completed_utc", "model_id", "vector_dimensions", "model_fingerprint", "last_run_indexed", "last_run_unchanged", "last_run_removed", "lexical_index_status", "lexical_indexed_chunks", "lexical_index_completed_utc"):
            value = get_meta(conn, key)
            if value is not None:
                print(f"{key}: {value}")
    finally:
        conn.close()
    return 0


def search(args: argparse.Namespace) -> int:
    _rag_cfg, cfg, _rag_root, working_root, _manifest = resolve_config(args)
    index_dir = (working_root / str(cfg["IndexDirectory"])).resolve()
    if not is_inside(working_root, index_dir):
        raise RuntimeError("Configured index directory must remain inside the generated RAG working folder.")
    db_path = index_dir / "dense_index.sqlite3"
    if not db_path.is_file():
        raise RuntimeError("Dense index not found. Generate the embedding index first.")
    model_path = Path(str(cfg["ModelPath"])).expanduser().resolve()
    model_files(model_path)
    check_memory_headroom(cfg)
    model_fp = model_fingerprint(model_path, index_dir, str(cfg.get("ExpectedModelWeightsSha256", "")))
    model, np = load_model(model_path, cfg)
    expected_dim = int(cfg.get("ExpectedDimensions", 1024))
    if int(model.get_sentence_embedding_dimension()) != expected_dim:
        raise RuntimeError("Loaded embedding model has an unexpected vector dimension.")
    query_vector = model.encode([args.query], convert_to_numpy=True, normalize_embeddings=True, show_progress_bar=False)
    query_vector = np.asarray(query_vector, dtype=np.float32).reshape(-1)
    conn = sqlite3.connect(str(db_path), timeout=60)
    try:
        stored_fp = get_meta(conn, "model_fingerprint")
        if stored_fp != model_fp:
            raise RuntimeError("The query model fingerprint does not match the index. Refusing to compare incompatible vectors.")
        index_status = get_meta(conn, "last_run_status")
        if index_status != "complete":
            raise RuntimeError(f"The vector index is not marked complete (status={index_status!r}). Resume or complete indexing before searching.")
        rows = conn.execute("SELECT chunk_id,source_relative_path,filename,chunk_index,text,vector,vector_dimensions FROM chunks")
        best: list[tuple[float, tuple[Any, ...]]] = []
        top_k = max(1, min(int(args.top_k), 50))
        while True:
            block = rows.fetchmany(512)
            if not block:
                break
            valid_rows = []
            vector_bytes = []
            for row in block:
                if int(row[6]) != expected_dim or len(row[5]) != expected_dim * 4:
                    continue
                valid_rows.append(row)
                vector_bytes.append(row[5])
            if not valid_rows:
                continue
            matrix = np.stack([np.frombuffer(blob, dtype="<f4") for blob in vector_bytes])
            scores = matrix @ query_vector
            for score, row in zip(scores, valid_rows):
                best.append((float(score), row))
            if len(best) > top_k * 4:
                best.sort(key=lambda x: x[0], reverse=True)
                del best[top_k:]
        best.sort(key=lambda x: x[0], reverse=True)
        print(f"\nTop {min(top_k, len(best))} dense matches for: {args.query}\n")
        for rank, (score, row) in enumerate(best[:top_k], start=1):
            preview = " ".join(str(row[4]).split())
            if len(preview) > 650:
                preview = preview[:647] + "..."
            print(f"{rank}. score={score:.4f} | {row[2]} | chunk={row[3]} | {row[1]}")
            print(f"   ChunkId: {row[0]}")
            print(f"   {preview}\n")
    finally:
        conn.close()
    return 0



def ensure_fts5(conn: sqlite3.Connection) -> None:
    """Create FTS5 external-content index and synchronization triggers."""
    try:
        conn.executescript("""
            CREATE VIRTUAL TABLE IF NOT EXISTS chunks_fts USING fts5(
                text, filename, source_relative_path,
                content='chunks', content_rowid='rowid',
                tokenize='unicode61 remove_diacritics 2'
            );
            CREATE TRIGGER IF NOT EXISTS chunks_ai AFTER INSERT ON chunks BEGIN
                INSERT INTO chunks_fts(rowid,text,filename,source_relative_path)
                VALUES(new.rowid,new.text,new.filename,new.source_relative_path);
            END;
            CREATE TRIGGER IF NOT EXISTS chunks_ad AFTER DELETE ON chunks BEGIN
                INSERT INTO chunks_fts(chunks_fts,rowid,text,filename,source_relative_path)
                VALUES('delete',old.rowid,old.text,old.filename,old.source_relative_path);
            END;
            CREATE TRIGGER IF NOT EXISTS chunks_au AFTER UPDATE ON chunks BEGIN
                INSERT INTO chunks_fts(chunks_fts,rowid,text,filename,source_relative_path)
                VALUES('delete',old.rowid,old.text,old.filename,old.source_relative_path);
                INSERT INTO chunks_fts(rowid,text,filename,source_relative_path)
                VALUES(new.rowid,new.text,new.filename,new.source_relative_path);
            END;
        """)
    except sqlite3.OperationalError as exc:
        if "fts5" in str(exc).lower() or "no such module" in str(exc).lower():
            raise RuntimeError("This Python SQLite build does not include FTS5. Dense retrieval remains available, but hybrid lexical retrieval cannot be built with this runtime.") from exc
        raise


def rebuild_lexical_index(args: argparse.Namespace) -> int:
    # FTS5 rebuild can be CPU-intensive on larger libraries; run it below normal priority.
    apply_compute_policy("DocumentExtraction")
    _rag_cfg, cfg, _rag_root, working_root, _manifest = resolve_config(args)
    index_dir = (working_root / str(cfg["IndexDirectory"])).resolve()
    if not is_inside(working_root, index_dir):
        raise RuntimeError("Configured index directory must remain inside the generated RAG working folder.")
    db_path = index_dir / "dense_index.sqlite3"
    if not db_path.is_file():
        raise RuntimeError("Dense vector index not found. Finish BGE-M3 indexing first.")
    conn = sqlite3.connect(str(db_path), timeout=120)
    try:
        if get_meta(conn, "last_run_status") != "complete":
            raise RuntimeError("Dense index is not marked complete. Finish or resume embedding before building lexical search.")
        ensure_fts5(conn)
        log("Rebuilding lexical index from existing chunk text. No BGE-M3 model is loaded.")
        conn.execute("INSERT INTO chunks_fts(chunks_fts) VALUES('rebuild')")
        count = int(conn.execute("SELECT COUNT(*) FROM chunks").fetchone()[0])
        set_meta(conn, "lexical_index_status", "complete")
        set_meta(conn, "lexical_indexed_chunks", count)
        set_meta(conn, "lexical_index_completed_utc", utc_now())
        set_meta(conn, "lexical_index_schema_version", 1)
        conn.commit()
        log(f"Lexical FTS5 index ready. Chunks={count}; SQLite={db_path}")
    finally:
        conn.close()
    return 0


def make_fts_query(query: str) -> str:
    # Use safe Unicode word tokens; quote every token so user input cannot inject FTS syntax.
    terms = re.findall(r"[^\W_]+", query, flags=re.UNICODE)
    terms = list(dict.fromkeys(t for t in terms if t.strip()))[:32]
    if not terms:
        return ""
    return " OR ".join('"' + term.replace('"', '""') + '"*' for term in terms)


def lexical_candidates(conn: sqlite3.Connection, query: str, limit: int) -> list[dict[str, Any]]:
    fts_query = make_fts_query(query)
    if not fts_query:
        return []
    try:
        rows = conn.execute("""
            SELECT c.chunk_id,c.source_relative_path,c.filename,c.chunk_index,c.text,bm25(chunks_fts) AS rank_score,c.document_id,c.source_id,c.source_name
            FROM chunks_fts JOIN chunks c ON c.rowid=chunks_fts.rowid
            WHERE chunks_fts MATCH ?
            ORDER BY rank_score ASC LIMIT ?
        """, (fts_query, int(limit))).fetchall()
    except sqlite3.OperationalError as exc:
        if "no such table" in str(exc).lower():
            raise RuntimeError("Lexical index has not been built. Choose 'Build/rebuild lexical index' before hybrid search.") from exc
        raise
    results=[]
    for rank,row in enumerate(rows, start=1):
        results.append({"chunk_id":row[0],"source_relative_path":row[1],"filename":row[2],"chunk_index":row[3],"text":row[4],"lexical_rank":rank,"bm25":float(row[5]),"document_id":row[6],"source_id":row[7],"source_name":row[8]})
    return results


def dense_candidates(conn: sqlite3.Connection, query_vector: Any, np: Any, expected_dim: int, limit: int) -> list[dict[str, Any]]:
    rows = conn.execute("SELECT chunk_id,source_relative_path,filename,chunk_index,text,vector,vector_dimensions,document_id,source_id,source_name FROM chunks")
    best: list[tuple[float, tuple[Any, ...]]] = []
    while True:
        block = rows.fetchmany(512)
        if not block:
            break
        valid_rows=[]; vector_bytes=[]
        for row in block:
            if int(row[6]) != expected_dim or len(row[5]) != expected_dim * 4:
                continue
            valid_rows.append(row); vector_bytes.append(row[5])
        if not valid_rows:
            continue
        matrix=np.stack([np.frombuffer(blob,dtype="<f4") for blob in vector_bytes])
        scores=matrix @ query_vector
        for score,row in zip(scores,valid_rows):
            best.append((float(score),row))
        if len(best)>limit*3:
            best.sort(key=lambda x:x[0],reverse=True); del best[limit:]
    best.sort(key=lambda x:x[0],reverse=True)
    results=[]
    for rank,(score,row) in enumerate(best[:limit],start=1):
        results.append({"chunk_id":row[0],"source_relative_path":row[1],"filename":row[2],"chunk_index":row[3],"text":row[4],"dense_rank":rank,"dense_score":float(score),"document_id":row[7],"source_id":row[8],"source_name":row[9]})
    return results


def render_retrieval_results(query: str, results: list[dict[str, Any]], top_k: int, mode: str) -> None:
    print(f"\nTop {min(top_k,len(results))} {mode} matches for: {query}\n")
    for rank,item in enumerate(results[:top_k],start=1):
        preview=" ".join(str(item.get("text","")).split())
        if len(preview)>650: preview=preview[:647]+"..."
        dense_rank=item.get("dense_rank","-"); lexical_rank=item.get("lexical_rank","-")
        print(f"{rank}. RRF={item.get('rrf_score',0):.6f} | dense_rank={dense_rank} | lexical_rank={lexical_rank} | {item.get('filename')} | chunk={item.get('chunk_index')} | {item.get('source_relative_path')}")
        print(f"   ChunkId: {item.get('chunk_id')}")
        print(f"   {preview}\n")


def hybrid_search(args: argparse.Namespace) -> int:
    _rag_cfg, cfg, _rag_root, working_root, _manifest = resolve_config(args)
    index_dir = (working_root / str(cfg["IndexDirectory"])).resolve()
    if not is_inside(working_root, index_dir):
        raise RuntimeError("Configured index directory must remain inside the generated RAG working folder.")
    db_path = index_dir / "dense_index.sqlite3"
    if not db_path.is_file():
        raise RuntimeError("Dense index not found. Generate the BGE-M3 index first.")
    model_path = Path(str(cfg["ModelPath"])).expanduser().resolve()
    model_files(model_path)

    # Check the database state before loading BGE-M3, avoiding a costly model load
    # when the dense or lexical index is incomplete.
    conn = sqlite3.connect(str(db_path), timeout=120)
    try:
        if get_meta(conn, "last_run_status") != "complete":
            raise RuntimeError("Dense index is not marked complete.")
        if get_meta(conn, "lexical_index_status") != "complete":
            raise RuntimeError("Lexical index is not ready. Run 'Build/rebuild lexical index' first; this operation does not load BGE-M3.")
        check_memory_headroom(cfg)
        model_fp = model_fingerprint(model_path, index_dir, str(cfg.get("ExpectedModelWeightsSha256", "")))
        if get_meta(conn, "model_fingerprint") != model_fp:
            raise RuntimeError("Query model fingerprint does not match the index. Refusing to compare incompatible vectors.")
        model, np = load_model(model_path, cfg)
        expected_dim = int(cfg.get("ExpectedDimensions", 1024))
        if int(model.get_sentence_embedding_dimension()) != expected_dim:
            raise RuntimeError("Loaded embedding model has an unexpected vector dimension.")
        qv = model.encode([args.query], batch_size=1, convert_to_numpy=True, normalize_embeddings=True, show_progress_bar=False)
        qv = np.asarray(qv, dtype=np.float32).reshape(-1)

        top_k = max(1, min(int(args.top_k), 50))
        candidate_limit = max(top_k * int(cfg.get("CandidateMultiplier", 8)), int(cfg.get("MinimumCandidateCount", 40)))
        candidate_limit = min(candidate_limit, int(cfg.get("MaximumCandidateCount", 200)))
        dense = dense_candidates(conn, qv, np, expected_dim, candidate_limit)
        lexical = lexical_candidates(conn, args.query, candidate_limit)
        dense_weight = float(cfg.get("DenseWeight", 1.0))
        lexical_weight = float(cfg.get("LexicalWeight", 1.0))
        rrf_k = max(1, int(cfg.get("ReciprocalRankConstant", 60)))
        merged: dict[str, dict[str, Any]] = {}
        for item in dense:
            merged[item["chunk_id"]] = dict(item)
        for item in lexical:
            merged.setdefault(item["chunk_id"], dict(item)).update({k: v for k, v in item.items() if k != "text"})
        dense_ranks = {x["chunk_id"]: x["dense_rank"] for x in dense}
        lexical_ranks = {x["chunk_id"]: x["lexical_rank"] for x in lexical}
        for cid, item in merged.items():
            item["dense_rank"] = dense_ranks.get(cid)
            item["lexical_rank"] = lexical_ranks.get(cid)
            item["rrf_score"] = (
                (dense_weight / (rrf_k + item["dense_rank"]) if item["dense_rank"] else 0.0)
                + (lexical_weight / (rrf_k + item["lexical_rank"]) if item["lexical_rank"] else 0.0)
            )
            item["retrieval_method"] = "dense+lexical" if cid in dense_ranks and cid in lexical_ranks else ("dense" if cid in dense_ranks else "lexical")
        results = sorted(merged.values(), key=lambda x: x["rrf_score"], reverse=True)
        render_retrieval_results(args.query, results, top_k, "hybrid")
        if args.output_json:
            output = Path(args.output_json).expanduser().resolve()
            if not is_inside(working_root, output):
                raise RuntimeError("Retrieval packet output must remain inside the generated RAG working folder.")
            output.parent.mkdir(parents=True, exist_ok=True)
            packet = {
                "SchemaVersion": 1,
                "CreatedAtUtc": utc_now(),
                "Query": args.query,
                "Mode": "dense+lexical_rrf",
                "ModelId": cfg.get("ModelId", "BAAI/bge-m3"),
                "ModelFingerprint": model_fp,
                "TopK": top_k,
                "CandidateLimit": candidate_limit,
                "Results": results[:top_k],
            }
            write_json_atomic(output, packet)
            print(f"Retrieval packet saved: {output}")
    finally:
        conn.close()
    return 0

def main() -> int:
    parser = argparse.ArgumentParser(description="LocalAI RAG embedding index")
    parser.add_argument("command", choices=["verify", "index", "status", "search", "hybrid-search", "rebuild-lexical", "diagnose"])
    parser.add_argument("--rag-config", required=True)
    parser.add_argument("--index-config", required=True)
    parser.add_argument("--rag-root", required=True)
    parser.add_argument("--top-k", type=int, default=6)
    parser.add_argument("--query", default="")
    parser.add_argument("--output-json", default="")
    args = parser.parse_args()
    try:
        if args.command == "status":
            return status(args)
        if args.command == "diagnose":
            _rag_cfg, cfg, rag_root, working_root, manifest = resolve_config(args)
            model_path = Path(str(cfg["ModelPath"])).expanduser().resolve()
            print(f"RAG root: {rag_root}")
            print(f"Prepared manifest: {manifest}")
            print(f"Model path: {model_path}")
            print(f"Model directory exists: {model_path.is_dir()}")
            print(f"Python: {sys.version.split()[0]}")
            available, total = available_memory_gb()
            if available is not None:
                print(f"Physical RAM available: {available:.2f} GiB / {total:.2f} GiB")
            compute_policy = get_compute_settings("RAGEmbedding")
            print(f"Legacy index-config Torch threads: {int(cfg.get('TorchThreads',2))}")
            print(f"Effective central-policy Torch threads: {int(compute_policy.get('TorchThreads',1))}")
            print(f"Effective inter-op threads: {int(compute_policy.get('TorchInteropThreads',1))}")
            print(f"Effective embedding batch size: {int(compute_policy.get('BatchSize',1))}")
            print(f"Effective inter-batch yield: {int(compute_policy.get('InterBatchDelayMs',1000))} ms")
            print(f"Process priority policy: {compute_policy.get('ProcessPriority','BelowNormal')}")
            try:
                import torch, numpy
                import sentence_transformers
                print(f"torch: {torch.__version__}; CUDA build: {torch.version.cuda}; indexing device: CPU")
                print(f"numpy: {numpy.__version__}; sentence-transformers: {sentence_transformers.__version__}")
            except Exception as exc:
                print(f"Runtime import check failed: {exc}")
                return 2
            try:
                files = model_files(model_path)
                print(f"Required model files present: {len(files)}")
                weights = model_path / "model.safetensors"
                print(f"Weights size: {weights.stat().st_size / (1024**3):.2f} GiB")
            except Exception as exc:
                print(f"Model folder check failed: {exc}")
                return 2
            print("No model was loaded and no documents were indexed by this diagnostic.")
            return 0
        if args.command == "verify":
            _rag_cfg, cfg, _rag_root, working_root, _manifest = resolve_config(args)
            model_path = Path(str(cfg["ModelPath"])).expanduser().resolve()
            model_files(model_path)
            index_dir = (working_root / str(cfg["IndexDirectory"])).resolve()
            if not is_inside(working_root, index_dir):
                raise RuntimeError("Configured index directory must remain inside the generated RAG working folder.")
            index_dir.mkdir(parents=True, exist_ok=True)
            check_memory_headroom(cfg)
            model_fp = model_fingerprint(model_path, index_dir, str(cfg.get("ExpectedModelWeightsSha256", "")))
            model, np = load_model(model_path, cfg)
            dim = int(model.get_sentence_embedding_dimension())
            if dim != int(cfg.get("ExpectedDimensions", 1024)):
                raise RuntimeError(f"Expected {cfg.get('ExpectedDimensions')} dimensions, got {dim}.")
            samples = [
                "LocalAI BGE-M3 local embedding verification.",
                "Die Pumpe wurde um 02:17 auf manuellen Betrieb umgestellt.",
                "La bomba se detuvo durante la noche.",
                "המשאבה הופעלה במצב ידני בשעה 02:17.",
                "水泵在凌晨两点十七分切换到了手动模式。",
                "Pumppu siirtyi käsikäyttöön kello 02.17.",
            ]
            for sample_text in samples:
                sample = model.encode([sample_text], batch_size=1, convert_to_numpy=True, normalize_embeddings=True, show_progress_bar=False)
                sample = np.asarray(sample, dtype=np.float32)
                if sample.shape != (1, dim):
                    raise RuntimeError(f"Sample embedding shape is {sample.shape}, expected (1, {dim}).")
                if not np.isfinite(sample).all():
                    raise RuntimeError("BGE-M3 produced a non-finite value during multilingual smoke testing.")
                norm = float(np.linalg.norm(sample[0]))
                if not (0.98 <= norm <= 1.02):
                    raise RuntimeError(f"Normalized embedding has unexpected vector norm {norm:.4f}.")
            log(f"Local model verified. Model=BAAI/bge-m3; dimensions={dim}; multilingual smoke texts=6; fingerprint={model_fp}")
            return 0
        if args.command == "index":
            return index_library(args)
        if args.command == "search":
            if not args.query.strip():
                raise RuntimeError("Search query is empty.")
            return search(args)
        if args.command == "rebuild-lexical":
            return rebuild_lexical_index(args)
        if args.command == "hybrid-search":
            if not args.query.strip():
                raise RuntimeError("Search query is empty.")
            return hybrid_search(args)
    except KeyboardInterrupt:
        log("Interrupted by user. Committed batches remain available for resume.")
        return 130
    except Exception as exc:
        log(f"ERROR: {exc}")
        return 2
    return 1

if __name__ == "__main__":
    sys.exit(main())
