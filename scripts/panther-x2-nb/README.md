# NB base-system build implementation

Status: CLOSED / HISTORICAL BASELINE (2026-12-19).

This directory now contains only the NB base-system Armbian preparation, source resolver, build-input export, dependency installation, and base network extension used by the independent NB flow.

- NB #44 / Linux 6.1.194 successful build and real-device acceptance remain historical evidence.
- NB does not own or build the RKNPU driver, NPU package, board NPU overlays, or RKNN Runtime.
- NPU follow-up scripts and their failed/incomplete variants have been moved to docs/archive/2026-12/nb44-followup-implementation/.
- NC has its own independent implementation in scripts/panther-x2-nc/ and does not consume NB scripts or artifacts.
- Do not add NPU integration code here.
