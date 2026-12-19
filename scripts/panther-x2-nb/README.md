# NB #44 historical build implementation

Status: CLOSED / HISTORICAL (2026-12-19).

This directory preserves the NB 6.1.y base-system build implementation associated with the completed NB #44 baseline and its historical follow-up attempts. NB #44 success evidence is retained in the NB #44 report. Subsequent failed/cancelled workflow runs are archived and are not inputs to NC.

- Do not add new NC functionality here.
- Do not treat NB #44 outputs, caches, config snapshots, headers, or Module.symvers as NC inputs.
- NC has its own implementation in scripts/panther-x2-nc/ and tests/panther-x2-nc/.
- The historical NB workflow and this directory remain for traceability; changes here must not be used as a shortcut for NC implementation.
