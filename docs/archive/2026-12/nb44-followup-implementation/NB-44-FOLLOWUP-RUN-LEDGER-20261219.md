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
| #51 | `49511169237` | `8aebadc4b68f1545a2e2319ab58acba5dc08ce6b` | 6.1.195 | `16869121416 / 16869620616 / 16869470888` |
| #61 | `50076135229` | `2f95754b1891bb95480af1a27fea1e67fc9855a9` | 6.1.195 | `17131614445 / 17133160966 / 17130909686` |
| #62 | `50076174215` | `e5dcc93bcf2c8bc5996246cc8638df25073cdf6d` | 6.1.195 | `17138111197 / 17136842867 / 17136787740` |
| #70 | `50240087541` | `cb4b49b52d4120971234eafa21a09293dcb17cbb` | 6.1.195 | `17203074967 / 17203543280 / 17203304053` |
| #71 | `50247265933` | `f3f08b4245d4ab03b5fc9954da6eb37754d8c042` | 6.1.195 | `17208245922 / 17207097619 / 17207817903` |
| #74 | `50247836697` | `4819be524a9492ec29311db02d6024a0aabcd28f` | 6.1.195 | `17211292662 / 17211357297 / 17211074110` |
| #78 | `50267137027` | `3fc16b4b92848581a3e1cb3708aa55607d5451e9` | 6.1.195 | `17217276518 / 17216584144 / 17216902638` |

All listed Artifacts were checked on 2026-12-19 and were not expired. Their published expiry dates are in the corresponding GitHub Actions run Artifact records. Preserve them as historical NB evidence; do not silently repurpose them as NC cache inputs.

## Failed and cancelled follow-up attempts

| Run | Run ID | Commit (12-char prefix) | Result / observed stop point | Artifact disposition |
|---:|---:|---|---|---|
| #45 | `49194755250` | `6083bbae5db748e3169ead232f86384c5e92d69e` | FAILED; no readable job/step record returned | No Artifacts |
| #46 | `49194772353` | `d4bb68d41f9fa13ec8950781075645186abd6e85` | FAILED; no readable job/step record returned | No Artifacts |
| #47 | `49194790030` | `d8481b535b5e6f385cc4c6c1fb154bbd60d761a2` | CANCELLED before completion | None recorded |
| #48 | `49194805952` | `0b4bc65b2603e65777ee5df85545f98e9ebb3768` | CANCELLED before completion | None recorded |
| #49 | `49195031428` | `6f845988cc450934be73f5bca2de930dd5e27d97` | CANCELLED before completion | None recorded |
| #50 | `49195047531` | `27c80d169e999325dc444da6706f9734bfab2e60` | CANCELLED before completion | None recorded |
| #52 | `50056491390` | `df635d291b9b94b24b3e490a7fd4e89d6b238ef4` | CANCELLED before completion | None recorded |
| #53 | `50056705846` | `175b4f7e9441a97991fe34346d29bbab08ef02ac` | CANCELLED before completion | None recorded |
| #54 | `50056771688` | `e9dc582931280b559b791161b895ad30e6dd75f6` | CANCELLED before completion | None recorded |
| #55 | `50056862649` | `b8336667cd431a72c333de8be8edbc39abc44c2e` | CANCELLED before completion | None recorded |
| #56 | `50075735943` | `5de4025a648008eda973cbb96f89c81f32ca87fa` | FAILED at “Run NPU extension staging regression tests” | No Artifacts |
| #57 | `50075800744` | `ce9fd33a686b0622d90fca0641384073c00d2a10` | FAILED at “Run NPU extension staging regression tests” | No Artifacts |
| #58 | `50075995553` | `ec7cba7b54c30fb8369f6aa1ecd5691163d46d72` | FAILED at “Run NPU extension staging regression tests” | No Artifacts |
| #59 | `50076071121` | `f4c749d6d211214e8626772515f8726f2209a4e2` | FAILED at “Run NPU extension staging regression tests” | No Artifacts |
| #60 | `50076101631` | `513cace1b3db12bcf06c2ec6a5704192bdc9c111` | FAILED at “Run NPU extension staging regression tests” | No Artifacts |
| #63 | `50218042355` | `6cf84c4ef614045ad7065f92cc3ec8f9f5293d3f` | FAILED during “Build Panther X2 with Armbian native pipeline” | Failure-log Artifact `17193035404` |
| #64 | `50219600252` | `6cf84c4ef614045ad7065f92cc3ec8f9f5293d3f` | FAILED during “Build Panther X2 with Armbian native pipeline” | Failure-log Artifact `17192243410` |
| #65 | `50220519219` | `d6c8bf341a7514bcbbb8ed0ed868a0d499645f12` | FAILED during “Build Panther X2 with Armbian native pipeline” | Failure-log Artifact `17192714052` |
| #66 | `50220542397` | `9c1a35b708f954dc9172fe89a449012c2fc0e1b4` | CANCELLED before completion | None recorded |
| #67 | `50220597445` | `adb56255cb44caa583a002bf5da74599a77eaa05` | CANCELLED before completion | None recorded |
| #68 | `50220622636` | `b57716d232896cc1eb5860bddaadd830e7c67b23` | CANCELLED before completion | None recorded |
| #69 | `50220640860` | `f0c6d0fe3c92cdbcaeae515f6395dd18eb171bdb` | FAILED at “Verify exact PR3 NPU package output” | Failure-log Artifact `17196500848` |
| #72 | `50247480609` | `e941896ab12a4eb63937aff5b74e2710f7fcca7d` | CANCELLED before completion | None recorded |
| #73 | `50247764484` | `beb75877f04061cd7ca66d0c7c478b21d38123fa` | CANCELLED before completion | None recorded |
| #75 | `50253244161` | `063957667dfd1ced5b434e66a1a5c27848fc2489` | CANCELLED before completion | None recorded |
| #76 | `50267123554` | `572d341b428a3bfbcf1b5be384413928916da510` | FAILED at “Run NPU extension staging regression tests” | No Artifacts |
| #77 | `50267130124` | `b180d4aba1c64d8f2685036e1f50eafe0c6364df` | CANCELLED before completion | None recorded |
| #79 | `50466754176` | `a9dd40dc55b3f7526da3bd3cda50003072268f31` | FAILED; no readable job/step record returned | No Artifacts |
| #80 | `50466788422` | `1c052e706515c4c4568298c164a7a7d04d5ee388` | FAILED; no readable job/step record returned | No Artifacts |
| #81 | `50466839586` | `3679358439b97bb1396b52245e54e5ec0ddd2357` | FAILED; no readable job/step record returned | No Artifacts |
| #82 | `50466871082` | `a26eeb175bd68c129159bcc4102bfc78b0759208` | FAILED; no readable job/step record returned | No Artifacts |
| #83 | `50468415025` | `4162bcf4278efe698342b1f27bf2dffb1210f157` | FAILED at “Resolve kernel, generate source-default config and select DTS” | No Artifacts |

The four failure-log Artifacts above were checked on 2026-12-19 and were not expired; their expiry date was 2027-01-01. No Artifact was found for the other failed/cancelled runs listed.

## Disposition

1. Keep successful NB #44 and later successful NB base-system build records as historical evidence.
2. Mark the failed/cancelled follow-up attempts above as ARCHIVED / DEPRECATED; do not rerun them as part of NC migration.
3. The NPU extension/package/test implementations from these follow-ups have been preserved under this archive directory and removed from the active NB/legacy-NPU namespaces.
4. NC must use its own pinned Linux 6.1.195 source, Framework pin, RKNPU source pin, DTS inputs, provenance, cache identity, and Armbian lifecycle. No NB Artifact or failure-run implementation is a required parent.
5. GitHub Actions run records and commit history remain untouched. This archive changes active repository ownership, not the historical GitHub evidence.
