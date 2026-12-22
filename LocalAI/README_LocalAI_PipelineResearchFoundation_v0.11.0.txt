LOCALAI PIPELINE RESEARCH FOUNDATION v0.11.0
===============================================

INSTALLATION
------------
1. Close the LocalAI main launcher and stop active pipelines.
2. Extract this ZIP directly into C:\LocalAI, preserving directories.
3. Run Apply_LocalAI_PipelineResearchFoundation_v0.11.0.bat.
4. Restart Start_LocalAI.bat.
5. Open Pipeline Runner and choose option 10.
6. Let both diagnostic suites finish. Review the existing reliability summary
   and the new Research Foundation report; neither should contain FAIL results.

This update adds optional per-pipeline hybrid retrieval and benchmark opt-in. It
also extends option 10 to run the new 12-check foundation suite after the existing
Pipeline Reliability diagnostics. It does not modify existing pipeline definitions,
model profiles, models, indexes or source libraries. Existing pipelines remain
unchanged unless their definitions explicitly opt in.

Important: the Research Assistance S/L pipeline is not included yet. Dynamic
numerical-claim extraction from arbitrary prose remains a required prerequisite.
This update only preserves existing static CalculationPlanPath verification.
See UpdatePayload/Documentation/PIPELINE_RESEARCH_FOUNDATION_v0.11.0.txt for the
full configuration contract, safety behaviour, limits and test status.
