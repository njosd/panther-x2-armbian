# NB #44 Follow-up Workflow Run Ledger

Date: 2026-12-19  
Workflow: `.github/workflows/build-panther-x2-nb.yml`  
Workflow ID: `450542847`

This ledger separates the successful NB #44 baseline from later NB workflow attempts. It is an audit record, not a source of NC build inputs. Run IDs, commits, Artifacts, caches, headers, Module.symvers, and failed-run source states are not NC dependencies.

## Authoritative NB #44 baseline

| Item | Value |
|---|---|
| Run | #44 / `49060568694` |
| Commit | `be87f88492eb06b6b86da23c0fd22c542b9144b8` |
| Result | SUCCESS |
| Kernel | `6.1.194` |
| Image SHA256 | `37ad5ed4d24784a01678193fee3072b20e612a5e60f3a94fb1310810e7fa742a` |
| Image Artifact | `16656182204` |
| Audit Artifact | `16656685525` |
| Debian package Artifact | `16656840085` |
| Framework commit | `3f3849bf50bfadff94d0d488eb968bdaf970dc72` |
| Kernel commit | `617de09a01778f2dd32faab2a3dc2630bded7eeb` |
| Artifact expiry checked | Not expired; current expiry dates are 2027-01-12 |

Real-device acceptance is recorded separately in `docs/reports/2026-12/PANTHER-X2-NB-44-6.1.194-EMMC-BOOT-AND-BASELINE-20261213.md`.

## Later successful NB base-system builds retained as historical evidence

These runs succeeded after #44, but they remain independent NB outputs. They are not NPU build parents and are not imported into NC.

| Run | Run ID | Commit (12-char prefix) | Kernel | Artifact IDs (image / audit / DEBs) |
|---:|---:|---|---|---|
| #51 | `49511169237` | `8aebadc4b68f` | 6.1.195 | `16869121416 / 16869620616 / 16869470888` |
| #61 | `50076135229` | `2f95754b1891` | 6.1.195 | `17131614445 / 17133160966 / 17130909686` |
| #62 | `50076174215` | `e5dcc93bcf2c` | 6.1.195 | `17138111197 / 17136842867 / 17136787740` |
| #70 | `50240087541` | `cb4b49b52d41` | 6.1.195 | `17203074967 / 17203543280 / 17203304053` |
| #71 | `50247265933` | `f3f08b4245d4` | 6.1.195 | `17208245922 / 17207097619 / 17207817903` |
| #74 | `50247836697` | `4819be524a94` | 6.1.195 | `17211292662 / 17211357297 / 17211074110` |
| #78 | `50267137027` | `3fc16b4b9284` | 6.1.195 | `17217276518 / 17216584144 / 17216902638` |

All listed Artifacts were checked on 2026-12-19 and were not expired. Their published expiry dates are in the corresponding GitHub Actions run Artifact records. Preserve them as historical NB evidence; do not silently repurpose them as NC cache inputs.

## Failed and cancelled follow-up attempts

| Run | Run ID | Commit (12-char prefix) | Result / observed stop point | Artifact disposition |
|---:|---:|---|---|---|
| #45 | `49194755250` | `6083bbae5db7` | FAILED; no readable job/step record returned | No Artifacts |
| #46 | `49194772353` | `d4bb68d41f9f` | FAILED; no readable job/step record returned | No Artifacts |
| #47 | `49194790030` | `d8481b535b5e` | CANCELLED before completion | None recorded |
| #48 | `49194805952` | `0b4bc65b2603` | CANCELLED before completion | None recorded |
| #49 | `49195031428` | `6f845988cc45` | CANCELLED before completion | None recorded |
| #50 | `49195047531` | `27c80d169e99` | CANCELLED before completion | None recorded |
| #52 | `50056491390` | `df635d291b9b` | CANCELLED before completion | None recorded |
| #53 | `50056705846` | `175b4f7e9441` | CANCELLED before completion | None recorded |
| #54 | `50056771688` | `e9dc58293128` | CANCELLED before completion | None recorded |
| #55 | `50056862649` | `b8336667cd43` | CANCELLED before completion | None recorded |
| #56 | `50075735943` | `5de4025a6480` | FAILED at “Run NPU extension staging regression tests” | No Artifacts |
| #57 | `50075800744` | `ce9fd33a686b` | FAILED at “Run NPU extension staging regression tests” | No Artifacts |
| #58 | `50075995553` | `ec7cba7b54c3` | FAILED at “Run NPU extension staging regression tests” | No Artifacts |
| #59 | `50076071121` | `f4c749d6d211` | FAILED at “Run NPU extension staging regression tests” | No Artifacts |
| #60 | `50076101631` | `513cace1b3db` | FAILED at “Run NPU extension staging regression tests” | No Artifacts |
| #63 | `50218042355` | `6cf84c4ef614` | FAILED during “Build Panther X2 with Armbian native pipeline” | Failure-log Artifact `17193035404` |
| #64 | `50219600252` | `6cf84c4ef614` | FAILED during “Build Panther X2 with Armbian native pipeline” | Failure-log Artifact `17192243410` |
| #65 | `50220519219` | `d6c8bf341a75` | FAILED during “Build Panther X2 with Armbian native pipeline” | Failure-log Artifact `17192714052` |
| #66 | `50220542397` | `9c1a35b708f9` | CANCELLED before completion | None recorded |
| #67 | `50220597445` | `adb56255cb44` | CANCELLED before completion | None recorded |
| #68 | `50220622636` | `b57716d23289` | CANCELLED before completion | None recorded |
| #69 | `50220640860` | `f0c6d0fe3c92` | FAILED at “Verify exact PR3 NPU package output” | Failure-log Artifact `17196500848` |
| #72 | `50247480609` | `e941896ab12a` | CANCELLED before completion | None recorded |
| #73 | `50247764484` | `beb75877f040` | CANCELLED before completion | None recorded |
| #75 | `50253244161` | `063957667dfd` | CANCELLED before completion | None recorded |
| #76 | `50267123554` | `572d341b428a` | FAILED at “Run NPU extension staging regression tests” | No Artifacts |
| #77 | `50267130124` | `b180d4aba1c6` | CANCELLED before completion | None recorded |
| #79 | `50466754176` | `a9dd40dc55b3` | FAILED; no readable job/step record returned | No Artifacts |
| #80 | `50466788422` | `1c052e706515` | FAILED; no readable job/step record returned | No Artifacts |
| #81 | `50466839586` | `3679358439b9` | FAILED; no readable job/step record returned | No Artifacts |
| #82 | `50466871082` | `a26eeb175bd6` | FAILED; no readable job/step record returned | No Artifacts |
| #83 | `50468415025` | `4162bcf4278e` | FAILED at “Resolve kernel, generate source-default config and select DTS” | No Artifacts |

The four failure-log Artifacts above were checked on 2026-12-19 and were not expired; their expiry date was 2027-01-01. No Artifact was found for the other failed/cancelled runs listed.

## Disposition

1. Keep successful NB #44 and later successful NB base-system build records as historical evidence.
2. Mark the failed/cancelled follow-up attempts above as ARCHIVED / DEPRECATED; do not rerun them as part of NC migration.
3. The NPU extension/package/test implementations from these follow-ups have been preserved under this archive directory and removed from the active NB/legacy-NPU namespaces.
4. NC must use its own pinned Linux 6.1.195 source, Framework pin, RKNPU source pin, DTS inputs, provenance, cache identity, and Armbian lifecycle. No NB Artifact or failure-run implementation is a required parent.
5. GitHub Actions run records and commit history remain untouched. This archive changes active repository ownership, not the historical GitHub evidence.
