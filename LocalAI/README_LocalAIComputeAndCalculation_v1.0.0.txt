LOCALAI v1.0.0 - COMPUTE POLICY AND CALCULATION VERIFIER
=======================================================

DOWNLOAD / INSTALL
------------------
1. Close the LocalAI main launcher. Stop any active embedding/indexing run first.
2. Extract the ZIP directly into C:\LocalAI, preserving folders.
3. Run Apply_LocalAIComputeAndCalculation_v1.0.0.bat.
4. Restart Start_LocalAI.bat.

The updater validates exact required paths rather than counting all files in UpdatePayload.
It backs up replaced scripts and preserves an existing Config\Compute\ResourcePolicy.json
so your later edits are not overwritten on reinstallation.

FIRST TEST: CALCULATION VERIFIER
--------------------------------
1. Select "Deterministic Calculation Verifier" in the main LocalAI menu.
2. Choose option 1: Run Kestrel Shelf arithmetic self-test.
3. Expect six calculations to verify, including 145.2 L nominal pump volume and a conservative
   300 ±50 L tank-decline interval. It also deliberately flags 27 L as an incorrect pump-volume claim.

To verify a calculation plan from an LLM or a manually prepared source:
1. Place a schema_version=1 JSON plan in Config\Calculations\Inbox.
2. Choose option 2 and enter its filename.
3. The verifier writes machine-readable JSON and a readable .txt report under Logs\Calculations.

FIRST TEST: CPU POLICY
----------------------
After installation, run the RAG Embedding and Indexing module and choose its diagnostics option.
It should show:
- Effective central-policy Torch threads: 1
- Effective inter-op threads: 1
- Effective embedding batch size: 1
- Effective inter-batch yield: 1000 ms

The displayed legacy index-config thread value may still say 6. That is intentional: the central
policy overrides it. It is not necessary to edit the old value manually.

KoboldCpp launch previews now show the effective CPU thread count and process priority.
Existing model profiles may say Threads=null or contain a larger number; the central cap applies
when launched through the LocalAI KoboldCpp / Runtime Manager route.

THERMAL SAFETY
--------------
The new policy is conservative, but it cannot guarantee a particular CPU temperature. It does not
have a verified live CPU-die temperature sensor yet and does not modify Windows power-plan limits.
If your CPU again approaches 100 C or the laptop shuts down, stop the workload rather than relying
on software throttling. Reduce KoboldCpp MaximumThreads to 2 and increase BGE InterBatchDelayMs.
Do not run indexing, OCR, reranking or CPU-offloaded large-model inference concurrently.

RAM / SSD NOTES
---------------
Closing Firefox, JDownloader and other applications before large jobs increases available RAM.
Windows standby/file cache is reclaimable and is not the same as memory committed to a model.
Low free SSD space does not make CPU workloads cooler; it can make paging and cache pressure worse.
Keep healthy free space on the Windows/system volume where possible.

WHAT THIS DOES NOT DO YET
------------------------
- The calculation verifier does not extract calculations from free-form text; a pipeline stage
  must first express candidate calculations as structured JSON. Automatic pipeline integration
  is the next step.
- No live sensor-driven pause/resume is enabled. A verified optional hardware sensor source is
  required before that is safe.
- Qwen3-Reranker integration is not included in this update.
