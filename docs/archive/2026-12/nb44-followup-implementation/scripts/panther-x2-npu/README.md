# Legacy Panther X2 NPU scripts — deprecated

Status: SUPERSEDED / ARCHIVE CANDIDATE (2026-12-19).

This directory is an earlier NPU/NC implementation namespace. Its package builder and preparation scripts are older than the current PR #21 NC implementation and are not used by the current NC workflows.

The active NC implementation is in scripts/panther-x2-nc/. In particular, do not copy this directory's older package builder over the NC implementation; it lacks the current full persisted-input identity handling and Framework commit resolution path.

This directory remains temporarily for Git-history traceability while repository-wide references are checked. No new work should be added here.
