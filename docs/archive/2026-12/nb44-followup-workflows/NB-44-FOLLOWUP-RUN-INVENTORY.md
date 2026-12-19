# NB #44 Follow-up Workflow Run Inventory

Inventory captured from GitHub Actions on 2026-12-19. This is an audit ledger only. None of these post-NB#44 experimental runs, branches, artifacts, caches, headers, or Module.symvers are NC inputs or parent artifacts.

## Baseline

- NB base build #44: Run ID `49060568694`, commit `be87f88492eb06b6b86da23c0fd22c542b9144b8`, branch `main`, SUCCESS (2026-12-13).
- Image Artifact `16656182204`; DEB Artifact `16656840085`; Audit Artifact `16656685525`.
- Accepted hardware baseline is documented in `docs/reports/2026-12/PANTHER-X2-NB-44-6.1.194-EMMC-BOOT-AND-BASELINE-20261213.md`.

## .github/workflows/build-panther-x2-nb.yml

NB base-system Armbian build (active entry; runs after #44 are historical NB attempts, not NC parents)

Count: 83; conclusions: failure=39, success=10, cancelled=34.

| Run | Run ID | Branch | Conclusion | Commit SHA | Created (UTC) |
|---:|---:|---|---|---|---|
| 83 | `50468415025` | `fix/npu-rootfs-install-provenance` | failure | `4162bcf4278efe698342b1f27bf2dffb1210f157` | 2026-12-19T09:02:28Z |
| 82 | `50466871082` | `fix/npu-rootfs-install-provenance` | failure | `a26eeb175bd68c129159bcc4102bfc78b0759208` | 2026-12-19T08:44:58Z |
| 81 | `50466839586` | `fix/npu-rootfs-install-provenance` | failure | `3679358439b97bb1396b52245e54e5ec0ddd2357` | 2026-12-19T08:44:35Z |
| 80 | `50466788422` | `fix/npu-rootfs-install-provenance` | failure | `1c052e706515c4c4568298c164a7a7d04d5ee388` | 2026-12-19T08:44:00Z |
| 79 | `50466754176` | `fix/npu-rootfs-install-provenance` | failure | `a9dd40dc55b3f7526da3bd3cda50003072268f31` | 2026-12-19T08:43:35Z |
| 78 | `50267137027` | `main` | success | `3fc16b4b92848581a3e1cb3708aa55607d5451e9` | 2026-12-18T09:32:23Z |
| 77 | `50267130124` | `main` | cancelled | `b180d4aba1c64d8f2685036e1f50eafe0c6364df` | 2026-12-18T09:32:21Z |
| 76 | `50267123554` | `main` | failure | `572d341b428a3bfbcf1b5be384413928916da510` | 2026-12-18T09:32:18Z |
| 75 | `50253244161` | `validation/rknpu-pr3-native-6.1.194-20261218` | cancelled | `063957667dfd1ced5b434e66a1a5c27848fc2489` | 2026-12-18T08:03:16Z |
| 74 | `50247836697` | `main` | success | `4819be524a9492ec29311db02d6024a0aabcd28f` | 2026-12-18T07:24:20Z |
| 73 | `50247764484` | `main` | cancelled | `beb75877f04061cd7ca66d0c7c478b21d38123fa` | 2026-12-18T07:23:49Z |
| 72 | `50247480609` | `main` | cancelled | `e941896ab12a4eb63937aff5b74e2710f7fcca7d` | 2026-12-18T07:21:46Z |
| 71 | `50247265933` | `main` | success | `f3f08b4245d4ab03b5fc9954da6eb37754d8c042` | 2026-12-18T07:20:14Z |
| 70 | `50240087541` | `main` | success | `cb4b49b52d4120971234eafa21a09293dcb17cbb` | 2026-12-18T06:27:13Z |
| 69 | `50220640860` | `validation/rknpu-pr3-native-6.1.194-20261218` | failure | `f0c6d0fe3c92cdbcaeae515f6395dd18eb171bdb` | 2026-12-18T03:54:22Z |
| 68 | `50220622636` | `validation/rknpu-pr3-native-6.1.194-20261218` | cancelled | `b57716d232896cc1eb5860bddaadd830e7c67b23` | 2026-12-18T03:54:12Z |
| 67 | `50220597445` | `validation/rknpu-pr3-native-6.1.194-20261218` | cancelled | `adb56255cb44caa583a002bf5da74599a77eaa05` | 2026-12-18T03:54:00Z |
| 66 | `50220542397` | `validation/rknpu-pr3-native-6.1.194-20261218` | cancelled | `9c1a35b708f954dc9172fe89a449012c2fc0e1b4` | 2026-12-18T03:53:33Z |
| 65 | `50220519219` | `validation/rknpu-pr3-native-6.1.194-20261218` | failure | `d6c8bf341a7514bcbbb8ed0ed868a0d499645f12` | 2026-12-18T03:53:22Z |
| 64 | `50219600252` | `validation/rknpu-pr3-native-6.1.194-20261218` | failure | `6cf84c4ef614045ad7065f92cc3ec8f9f5293d3f` | 2026-12-18T03:45:51Z |
| 63 | `50218042355` | `validation/rknpu-pr3-native-6.1.194-20261218` | failure | `6cf84c4ef614045ad7065f92cc3ec8f9f5293d3f` | 2026-12-18T03:33:26Z |
| 62 | `50076174215` | `main` | success | `e5dcc93bcf2c8bc5996246cc8638df25073cdf6d` | 2026-12-17T14:29:34Z |
| 61 | `50076135229` | `main` | success | `2f95754b1891bb95480af1a27fea1e67fc9855a9` | 2026-12-17T14:29:23Z |
| 60 | `50076101631` | `main` | failure | `513cace1b3db12bcf06c2ec6a5704192bdc9c111` | 2026-12-17T14:29:13Z |
| 59 | `50076071121` | `main` | failure | `f4c749d6d211214e8626772515f8726f2209a4e2` | 2026-12-17T14:29:04Z |
| 58 | `50075995553` | `main` | failure | `ec7cba7b54c30fb8369f6aa1ecd5691163d46d72` | 2026-12-17T14:28:42Z |
| 57 | `50075800744` | `main` | failure | `ce9fd33a686b0622d90fca0641384073c00d2a10` | 2026-12-17T14:27:44Z |
| 56 | `50075735943` | `main` | failure | `5de4025a648008eda973cbb96f89c81f32ca87fa` | 2026-12-17T14:27:25Z |
| 55 | `50056862649` | `main` | cancelled | `b8336667cd431a72c333de8be8edbc39abc44c2e` | 2026-12-17T12:50:21Z |
| 54 | `50056771688` | `main` | cancelled | `e9dc582931280b559b791161b895ad30e6dd75f6` | 2026-12-17T12:49:52Z |
| 53 | `50056705846` | `main` | cancelled | `175b4f7e9441a97991fe34346d29bbab08ef02ac` | 2026-12-17T12:49:30Z |
| 52 | `50056491390` | `main` | cancelled | `df635d291b9b94b24b3e490a7fd4e89d6b238ef4` | 2026-12-17T12:48:17Z |
| 51 | `49511169237` | `main` | success | `8aebadc4b68f1545a2e2319ab58acba5dc08ce6b` | 2026-12-15T09:45:55Z |
| 50 | `49195047531` | `main` | cancelled | `27c80d169e999325dc444da6706f9734bfab2e60` | 2026-12-14T01:56:44Z |
| 49 | `49195031428` | `main` | cancelled | `6f845988cc450934be73f5bca2de930dd5e27d97` | 2026-12-14T01:56:35Z |
| 48 | `49194805952` | `main` | cancelled | `0b4bc65b2603e65777ee5df85545f98e9ebb3768` | 2026-12-14T01:54:35Z |
| 47 | `49194790030` | `main` | cancelled | `d8481b535b5e6f385cc4c6c1fb154bbd60d761a2` | 2026-12-14T01:54:26Z |
| 46 | `49194772353` | `main` | failure | `d4bb68d41f9fa13ec8950781075645186abd6e85` | 2026-12-14T01:54:17Z |
| 45 | `49194755250` | `main` | failure | `6083bbae5db748e3169ead232f86384c5e92d69e` | 2026-12-14T01:54:08Z |
| 44 | `49060568694` | `main` | success | `be87f88492eb06b6b86da23c0fd22c542b9144b8` | 2026-12-13T03:15:21Z |
| 43 | `49060541741` | `main` | cancelled | `bc300d5bcb12b8cdc507e03793cdf310de79983d` | 2026-12-13T03:15:05Z |
| 42 | `48975274782` | `main` | success | `b2ff34a5b064f920813abe758a6f0c546296e65e` | 2026-12-12T12:39:41Z |
| 41 | `48975270761` | `main` | failure | `27ceefe25eb6e1064c6a2861b5b9c807cc8e308d` | 2026-12-12T12:39:38Z |
| 40 | `48975115771` | `main` | failure | `0988bd800036600c8ab637179246503067dd5388` | 2026-12-12T12:37:56Z |
| 39 | `48975113737` | `main` | cancelled | `925503dc6645e2fa1f28fca7159a7c50d71b68f7` | 2026-12-12T12:37:54Z |
| 38 | `48975017121` | `main` | cancelled | `0c17b7f2a2ed3910e294b961fcd271aae23f1e9b` | 2026-12-12T12:36:50Z |
| 37 | `48974954448` | `main` | cancelled | `1d4d24131dabc40ba071c9c53af3ac6d0b4cc9d8` | 2026-12-12T12:36:08Z |
| 36 | `48974951685` | `main` | cancelled | `f904a21679c34b6e0c0354c1d967b04bdaf9e0bf` | 2026-12-12T12:36:07Z |
| 35 | `48974834075` | `main` | cancelled | `c9d9a38e4ace0ffb116de6b1f970687f487940b1` | 2026-12-12T12:34:53Z |
| 34 | `48974770024` | `main` | cancelled | `c7600b3a2c2b09b360ea60fafc6e01f3e01076c1` | 2026-12-12T12:34:10Z |
| 33 | `48971823771` | `main` | failure | `a8f340329187e0b260a2057b465f66650128d82c` | 2026-12-12T12:02:06Z |
| 32 | `48971784331` | `main` | cancelled | `0cc3b51cfa66be98782e480ae9497f93faa313a6` | 2026-12-12T12:01:41Z |
| 31 | `48971760714` | `main` | cancelled | `09b17377e379872c2f5d8bf12bac008f0462f474` | 2026-12-12T12:01:26Z |
| 30 | `48969697403` | `main` | cancelled | `77f58f080d73f2a197e439ba1183bdb24ac454a3` | 2026-12-12T11:38:34Z |
| 29 | `48969131971` | `main` | cancelled | `4f003ebaccb40a160435658e4c0d6cff06c6c4eb` | 2026-12-12T11:32:18Z |
| 28 | `48962259641` | `main` | success | `e7199886562b3bb88baa024c48ea0bfd01a9f2ae` | 2026-12-12T10:16:51Z |
| 27 | `48959259317` | `main` | failure | `ebef85b7e723740da9c1bda2f39aee1da08005b7` | 2026-12-12T09:43:41Z |
| 26 | `48958248772` | `main` | failure | `b59b12e52083df1d7eda541c27cc819e4d600048` | 2026-12-12T09:32:40Z |
| 25 | `48958230242` | `main` | cancelled | `0c0c433455e1aca9eb17ab7d6501a0512808d0d0` | 2026-12-12T09:32:28Z |
| 24 | `48958227421` | `main` | cancelled | `4eefec9f4ad14d1d8d5d620bfa1a91656f68e0db` | 2026-12-12T09:32:27Z |
| 23 | `48957818756` | `main` | cancelled | `240c866fe0daf7b3c3e9a395a9b552e7d59fab8f` | 2026-12-12T09:28:09Z |
| 22 | `48957813531` | `main` | failure | `368482853e51ef883134aac10652bfe2a9432b04` | 2026-12-12T09:28:06Z |
| 21 | `48956844537` | `main` | failure | `04f43cc03dc982be5cc9a7d04c45389cf51ae636` | 2026-12-12T09:17:23Z |
| 20 | `48956818347` | `main` | failure | `639bd5f1537ad26425f2d4e38732755656ad8782` | 2026-12-12T09:17:06Z |
| 19 | `48955125855` | `main` | failure | `f751d7f01d3865fa2c64e434bfcb480f351b8119` | 2026-12-12T08:58:36Z |
| 18 | `48955122069` | `main` | cancelled | `044cf8da70af6d91cc3823c5c0d6ca92a0bc518f` | 2026-12-12T08:58:33Z |
| 17 | `48955080045` | `main` | cancelled | `a42b6dc20881f741579be209d8d58592f790b280` | 2026-12-12T08:58:04Z |
| 16 | `48952101791` | `main` | failure | `c3bf18b44a3f55d43102ce6099c069091485fbe6` | 2026-12-12T08:25:00Z |
| 15 | `48951010183` | `main` | failure | `05061f427d450f9ae6d21f212de5433ff65e1186` | 2026-12-12T08:12:44Z |
| 14 | `48910468479` | `main` | failure | `6177ce7581ab37f095b56da9348498f15db25111` | 2026-12-12T01:05:41Z |
| 13 | `48910366855` | `main` | failure | `0759e091cc5f07b890966e65ef2e5bfef1003420` | 2026-12-12T01:04:51Z |
| 12 | `48909366724` | `main` | failure | `c20918f5bb209b38554a0d835b817aa3b44adf30` | 2026-12-12T00:56:22Z |
| 11 | `48908908303` | `main` | failure | `38c2b64797557b5894ad26e8fe5e2b7ecf5f4b9f` | 2026-12-12T00:52:24Z |
| 10 | `48908187590` | `main` | failure | `a537b63f87f703609c454783f20fe01bf2d55057` | 2026-12-12T00:46:18Z |
| 9 | `48907971254` | `main` | failure | `611b6dccb81f5087b0f96689c7622d4d422192d4` | 2026-12-12T00:44:32Z |
| 8 | `48907867755` | `main` | cancelled | `852989cb05e0fdc233db4cb9104ea6f92829fb7b` | 2026-12-12T00:43:39Z |
| 7 | `48907393960` | `main` | failure | `5e1584c8cd4c3a3145002dd33c2f179ed8741137` | 2026-12-12T00:39:46Z |
| 6 | `48907388853` | `main` | cancelled | `e74a010a2c3914130f28a3ecbb81046eaa7841e2` | 2026-12-12T00:39:43Z |
| 5 | `48907197383` | `main` | cancelled | `229a37824d70250893082502faaa0f0f953ecac5` | 2026-12-12T00:38:08Z |
| 4 | `48907069074` | `main` | failure | `c99fd84b8f8d34551d40a6002c20ef2da75dcd70` | 2026-12-12T00:37:05Z |
| 3 | `48906481941` | `main` | failure | `55e72a6d56cc464c0b43db97602868c70682941a` | 2026-12-12T00:32:15Z |
| 2 | `48906352055` | `main` | failure | `8e2bcfe0a94082638f0da3d61be56c6be4135b31` | 2026-12-12T00:31:13Z |
| 1 | `48906079305` | `main` | failure | `f2ebc741345f5c4582aca1217674d6f246fae265` | 2026-12-12T00:29:09Z |

## .github/workflows/test-panther-x2-nb-npu-rootfs.yml

NB #44 NPU RootFS integration experiments (archived workflow)

Count: 57; conclusions: failure=32, success=25.

| Run | Run ID | Branch | Conclusion | Commit SHA | Created (UTC) |
|---:|---:|---|---|---|---|
| 57 | `50469725884` | `fix/npu-rootfs-install-provenance` | failure | `8c576f760e16644ee5a44fd2cde7829f24651986` | 2026-12-19T09:16:21Z |
| 56 | `50467054068` | `fix/npu-rootfs-install-provenance` | success | `4162bcf4278efe698342b1f27bf2dffb1210f157` | 2026-12-19T08:46:58Z |
| 55 | `50467032936` | `fix/npu-rootfs-install-provenance` | success | `b0bbefa24bf784c91a735e6b7f7a8efe5bc9f491` | 2026-12-19T08:46:43Z |
| 54 | `50466973018` | `fix/npu-rootfs-install-provenance` | success | `13a8fcd60ec786cb1ca65401382694f9152635cc` | 2026-12-19T08:46:01Z |
| 53 | `50466872596` | `fix/npu-rootfs-install-provenance` | failure | `a26eeb175bd68c129159bcc4102bfc78b0759208` | 2026-12-19T08:44:59Z |
| 52 | `50466840573` | `fix/npu-rootfs-install-provenance` | failure | `3679358439b97bb1396b52245e54e5ec0ddd2357` | 2026-12-19T08:44:36Z |
| 51 | `50466789783` | `fix/npu-rootfs-install-provenance` | failure | `1c052e706515c4c4568298c164a7a7d04d5ee388` | 2026-12-19T08:44:01Z |
| 50 | `50466755182` | `fix/npu-rootfs-install-provenance` | failure | `a9dd40dc55b3f7526da3bd3cda50003072268f31` | 2026-12-19T08:43:36Z |
| 49 | `50466707645` | `fix/npu-rootfs-install-provenance` | failure | `13cc129ac2b88164f0874277883da9bcec77cee6` | 2026-12-19T08:43:04Z |
| 48 | `50466340142` | `fix/npu-rootfs-install-provenance` | success | `6dce0266ab1ab34511a253bf886a76bdc2ea38f9` | 2026-12-19T08:39:00Z |
| 47 | `50466324555` | `fix/npu-rootfs-install-provenance` | failure | `0c92232fedca758817c3ecf19727f0339cce3449` | 2026-12-19T08:38:49Z |
| 46 | `50466217726` | `fix/npu-rootfs-install-provenance` | success | `ad8be02a5c20334e6fc54eae838f17cf4e71dc89` | 2026-12-19T08:37:36Z |
| 45 | `50466207223` | `fix/npu-rootfs-install-provenance` | success | `a1933325a2a80d86864b7053838d9fb6ccc40cef` | 2026-12-19T08:37:28Z |
| 44 | `50466152513` | `fix/npu-rootfs-install-provenance` | success | `ccbb9d22bb06e2b99880a0b3627f371dd947029c` | 2026-12-19T08:36:51Z |
| 43 | `50466141843` | `fix/npu-rootfs-install-provenance` | success | `8c2a23f0ecc4a45993a67b33018eb849f9b39d1f` | 2026-12-19T08:36:44Z |
| 42 | `50466090209` | `fix/npu-rootfs-install-provenance` | success | `94060c39823ece49f55868966c1a888f73b2e310` | 2026-12-19T08:36:09Z |
| 41 | `50466038811` | `fix/npu-rootfs-install-provenance` | failure | `ef0602cbc0706c18fa772ad3b863131429a3ce35` | 2026-12-19T08:35:36Z |
| 40 | `50465987539` | `fix/npu-rootfs-install-provenance` | failure | `c980c21e6ca66ea9c6f171b2c6c97ba9f4b1c67b` | 2026-12-19T08:35:05Z |
| 39 | `50465956470` | `fix/npu-rootfs-install-provenance` | failure | `2260fb3646efba86b78235876935ba5f067456df` | 2026-12-19T08:34:46Z |
| 38 | `50464873229` | `fix/npu-rootfs-install-provenance` | success | `c8af6b7120f3992240005de51e2ee94be0064962` | 2026-12-19T08:22:54Z |
| 37 | `50464850148` | `fix/npu-rootfs-install-provenance` | failure | `d7963c25541474d44260d8b9ae7033bd668721c8` | 2026-12-19T08:22:38Z |
| 36 | `50464591119` | `fix/npu-rootfs-install-provenance` | failure | `551336f8f02cddb7aefdb62bebb0a4f3060a9eb3` | 2026-12-19T08:19:58Z |
| 35 | `50464287451` | `fix/npu-rootfs-install-provenance` | failure | `c91375d507cc86fa8aeff75acb08810fbfffdcf1` | 2026-12-19T08:16:37Z |
| 34 | `50464255993` | `fix/npu-rootfs-install-provenance` | failure | `a9c907743f2cd41355806c1e55a8f4c3abc60c35` | 2026-12-19T08:16:17Z |
| 33 | `50458855005` | `fix/npu-rootfs-install-provenance` | success | `22b590ce94ae48caf873a6b1a8b580a9c64581d9` | 2026-12-19T07:16:27Z |
| 32 | `50458797258` | `fix/npu-rootfs-install-provenance` | failure | `176230f57b1b26ec8795f9e1041e79707a0333ba` | 2026-12-19T07:15:47Z |
| 31 | `50458743582` | `fix/npu-rootfs-install-provenance` | failure | `ca6e617570c8a3059225f3dc70267f4bcb097f4e` | 2026-12-19T07:15:15Z |
| 30 | `50458705513` | `fix/npu-rootfs-install-provenance` | failure | `1ac7752481a70087da923e96bd9f0a1234903956` | 2026-12-19T07:14:49Z |
| 29 | `50458641721` | `fix/npu-rootfs-install-provenance` | failure | `30f32977a0cd79ecd901296383344e0dd04d075a` | 2026-12-19T07:14:04Z |
| 28 | `50458574758` | `fix/npu-rootfs-install-provenance` | failure | `8e098c60a3b3fbaf115e473eec7c31ece3d33fa5` | 2026-12-19T07:13:20Z |
| 27 | `50458524442` | `fix/npu-rootfs-install-provenance` | failure | `952ef25d55b6be19260f59623c303ccb4a04e2f1` | 2026-12-19T07:12:48Z |
| 26 | `50458486305` | `fix/npu-rootfs-install-provenance` | failure | `ca27c429706932ae1e2f11644a24c16cc5b7e01b` | 2026-12-19T07:12:22Z |
| 25 | `50458205846` | `fix/npu-rootfs-install-provenance` | success | `55c9a022b6ac7ad5af5323cfc1fb09c8ba5ab53b` | 2026-12-19T07:09:26Z |
| 24 | `50453899521` | `fix/npu-rootfs-install-provenance` | success | `25050d5a7ca6e1a0429db8346bfd167a8a2367d3` | 2026-12-19T06:22:07Z |
| 23 | `50453851698` | `fix/npu-rootfs-install-provenance` | failure | `f70e4a6c5345146e75781c402d0cf8fc720df02b` | 2026-12-19T06:21:37Z |
| 22 | `50453778524` | `fix/npu-rootfs-install-provenance` | failure | `144ae40c663dac6841dacb94c91e781cf8299f35` | 2026-12-19T06:20:52Z |
| 21 | `50453694724` | `fix/npu-rootfs-install-provenance` | failure | `eec0880b1c78a7d84b5c0d3c71d993ad8528c293` | 2026-12-19T06:20:02Z |
| 20 | `50453397175` | `fix/npu-rootfs-install-provenance` | success | `ef8a4c3ba6f256d745d5b7965474750b8c13ab32` | 2026-12-19T06:16:51Z |
| 19 | `50453357728` | `fix/npu-rootfs-install-provenance` | failure | `78e80f63d7368fc9dd8abcdec1be8ffaf1c32607` | 2026-12-19T06:16:27Z |
| 18 | `50449550569` | `fix/npu-rootfs-install-provenance` | success | `3cd3009be14b075b19bc2a42cc27d0b5d9d12b94` | 2026-12-19T05:34:17Z |
| 17 | `50449524926` | `fix/npu-rootfs-install-provenance` | success | `70db5f763bc6f0c8d62c912a0a243306d9f12f71` | 2026-12-19T05:34:00Z |
| 16 | `50449453392` | `fix/npu-rootfs-install-provenance` | success | `dde3bd6ec37bcf902fe640ef4ff7febefae87263` | 2026-12-19T05:33:13Z |
| 15 | `50449410535` | `fix/npu-rootfs-install-provenance` | failure | `1a686c5758e1dc93ba4726152d66986529987307` | 2026-12-19T05:32:44Z |
| 14 | `50449335148` | `fix/npu-rootfs-install-provenance` | success | `b6744441c41971b5947384d130ca3b8d7c2efd30` | 2026-12-19T05:31:56Z |
| 13 | `50449318554` | `fix/npu-rootfs-install-provenance` | failure | `c63a1c5c416c29183abc37aeae94df3be1af22ed` | 2026-12-19T05:31:45Z |
| 12 | `50449291528` | `fix/npu-rootfs-install-provenance` | failure | `34a9b6913cb2bd8ebc9699ba86a0b62709005a5e` | 2026-12-19T05:31:28Z |
| 11 | `50449254987` | `fix/npu-rootfs-install-provenance` | failure | `8026c4f9f48be89361b10087191d6ccd48853c6c` | 2026-12-19T05:31:06Z |
| 10 | `50449219443` | `fix/npu-rootfs-install-provenance` | failure | `7ca5c3e11e72d4da836f9027d3066447c6e1b411` | 2026-12-19T05:30:45Z |
| 9 | `50449165459` | `fix/npu-rootfs-install-provenance` | failure | `e1257c71ba01975ba7006abf75537de0ac6df80f` | 2026-12-19T05:30:14Z |
| 8 | `50429009214` | `fix/npu-rootfs-install-provenance` | success | `882ccdf87dfdda3f309034af87af3303ae2f1ded` | 2026-12-19T02:02:03Z |
| 7 | `50428992078` | `fix/npu-rootfs-install-provenance` | success | `ea70a87029a6b7d57ec35535335dc92ced558352` | 2026-12-19T02:01:53Z |
| 6 | `50428935999` | `fix/npu-rootfs-install-provenance` | success | `808f1abf5370e613545b850df34133b733206283` | 2026-12-19T02:01:21Z |
| 5 | `50428915605` | `fix/npu-rootfs-install-provenance` | success | `41f0939c221c91d376041c458e03e5640926de2e` | 2026-12-19T02:01:10Z |
| 4 | `50428902662` | `fix/npu-rootfs-install-provenance` | success | `d3d4e0317d5170f7a0e5c7b4938c332896ff14cf` | 2026-12-19T02:01:03Z |
| 3 | `50425617681` | `fix/npu-rootfs-install-provenance` | success | `737edc8ace58f2472655919b4c790caa289d3ec9` | 2026-12-19T01:30:12Z |
| 2 | `50425564933` | `fix/npu-rootfs-install-provenance` | failure | `f1fe6f2b1a944816c48c9f06c8222ef173e1d953` | 2026-12-19T01:29:46Z |
| 1 | `50425501075` | `fix/npu-rootfs-install-provenance` | success | `7526d90b73301dcdfc6b10db3d6631aecf14eda9` | 2026-12-19T01:29:08Z |

## .github/workflows/test-rknpu-nb-6.1.194.yml

RKNPU module/L2 validation against NB #44 Linux 6.1.194 (archived workflow)

Count: 188; conclusions: success=35, failure=121, cancelled=32.

| Run | Run ID | Branch | Conclusion | Commit SHA | Created (UTC) |
|---:|---:|---|---|---|---|
| 188 | `50078133141` | `verify/rknpu-a3b-nb-6.1.194` | success | `921455495984b2899e45a60bb90e0288bdf27cf0` | 2026-12-17T14:38:48Z |
| 187 | `50076721766` | `verify/rknpu-a3b-nb-6.1.194` | failure | `2539f5580c9fb760b118d024e1cda44b8fa18ccf` | 2026-12-17T14:32:08Z |
| 186 | `50075500590` | `verify/rknpu-a3b-nb-6.1.194` | success | `336422b8a7c9bcde0420b7b1b74913a2d68e14a2` | 2026-12-17T14:26:16Z |
| 185 | `50074383160` | `verify/rknpu-a3b-nb-6.1.194` | success | `d58088217f0fd61e93de699bb42ebccb7f5164cf` | 2026-12-17T14:20:53Z |
| 184 | `50073933776` | `verify/rknpu-a3b-nb-6.1.194` | failure | `7756bcd1f646924553990196826196216014d5f0` | 2026-12-17T14:18:45Z |
| 183 | `50073459100` | `verify/rknpu-a3b-nb-6.1.194` | failure | `382708cbfdafa6cf07864299138b51942fea0c84` | 2026-12-17T14:16:25Z |
| 182 | `50072719390` | `verify/rknpu-a3b-nb-6.1.194` | failure | `d56378067d26845ce2ab61733493b1077011db40` | 2026-12-17T14:12:49Z |
| 181 | `50071954950` | `verify/rknpu-a3b-nb-6.1.194` | failure | `7e8b587d312718e125c495a87675903517b8fa38` | 2026-12-17T14:09:05Z |
| 180 | `50048922726` | `debug/rknpu-canary-offset-20261217` | success | `472cd507e5cb416fcbf765228cf64e9f99958c99` | 2026-12-17T12:06:32Z |
| 179 | `50048246994` | `debug/rknpu-canary-offset-20261217` | failure | `3229b11fb6e441c70ba8fab27fc2584a1b71c1f0` | 2026-12-17T12:02:50Z |
| 178 | `50047497964` | `debug/rknpu-canary-offset-20261217` | failure | `aa8744256c7cc3a81543d53ca31e57945278712d` | 2026-12-17T11:58:39Z |
| 177 | `50046863638` | `debug/rknpu-canary-offset-20261217` | failure | `4671fc89f9cfd53225d31f5bcf4e6007b1ec0960` | 2026-12-17T11:54:54Z |
| 176 | `50046371866` | `verify/rknpu-a3b-nb-6.1.194` | failure | `7859b2a3cea15c42252fc5e0d1caa767622c2860` | 2026-12-17T11:52:02Z |
| 175 | `50044865559` | `verify/rknpu-a3b-nb-6.1.194` | failure | `7859b2a3cea15c42252fc5e0d1caa767622c2860` | 2026-12-17T11:43:15Z |
| 174 | `50044446664` | `verify/rknpu-a3b-nb-6.1.194` | failure | `7859b2a3cea15c42252fc5e0d1caa767622c2860` | 2026-12-17T11:40:49Z |
| 173 | `50043698721` | `verify/rknpu-a3b-nb-6.1.194` | failure | `0ad16a83fbc1b5bdc4811b3fcfbaf47c8224c44a` | 2026-12-17T11:36:26Z |
| 172 | `50043385710` | `verify/rknpu-a3b-nb-6.1.194` | failure | `0ad16a83fbc1b5bdc4811b3fcfbaf47c8224c44a` | 2026-12-17T11:34:39Z |
| 171 | `50043310074` | `verify/rknpu-a3b-nb-6.1.194` | failure | `05da7757d6fe2263625e2f605a560a8ab171d213` | 2026-12-17T11:34:14Z |
| 170 | `50042569758` | `verify/rknpu-a3b-nb-6.1.194` | failure | `eb0845e3db389f798ba9590448168a5d7e56f3ca` | 2026-12-17T11:30:01Z |
| 169 | `50041959799` | `verify/rknpu-a3b-nb-6.1.194` | failure | `57fffc3014f5f1fde43af2456beb01b5725599c8` | 2026-12-17T11:26:20Z |
| 168 | `50008352723` | `verify/rknpu-a3b-nb-6.1.194` | failure | `4c9821391ffd1ac9137cb08276370ae5a4bda620` | 2026-12-17T08:16:07Z |
| 167 | `50003240816` | `verify/rknpu-a3b-nb-6.1.194` | failure | `e98e0dcb30450a6d2689e28cebad723ff8991ff0` | 2026-12-17T07:43:20Z |
| 166 | `50001983674` | `verify/rknpu-a3b-nb-6.1.194` | success | `74c3fb36d1757926ad6374fcc28ab45220570958` | 2026-12-17T07:34:53Z |
| 165 | `49999922032` | `verify/rknpu-a3b-nb-6.1.194` | success | `37ea3407b06d4ce2bf3856810bb6f44b58d86375` | 2026-12-17T07:21:07Z |
| 164 | `49999334706` | `verify/rknpu-a3b-nb-6.1.194` | success | `37ea3407b06d4ce2bf3856810bb6f44b58d86375` | 2026-12-17T07:17:13Z |
| 163 | `49997868974` | `verify/rknpu-a3b-nb-6.1.194` | success | `37ea3407b06d4ce2bf3856810bb6f44b58d86375` | 2026-12-17T07:07:31Z |
| 162 | `49995608349` | `verify/rknpu-a3b-nb-6.1.194` | success | `37ea3407b06d4ce2bf3856810bb6f44b58d86375` | 2026-12-17T06:51:52Z |
| 161 | `49993600516` | `verify/rknpu-a3b-nb-6.1.194` | success | `0def1d8098d141e508dd73d5762a21afc79a8f90` | 2026-12-17T06:37:47Z |
| 160 | `49992263462` | `verify/rknpu-a3b-nb-6.1.194` | success | `cfd4b9698d8bd991ed789bcd29f91df9a9189b90` | 2026-12-17T06:28:33Z |
| 159 | `49990194218` | `verify/rknpu-a3b-nb-6.1.194` | success | `cfd4b9698d8bd991ed789bcd29f91df9a9189b90` | 2026-12-17T06:14:02Z |
| 158 | `49989616018` | `verify/rknpu-a3b-nb-6.1.194` | failure | `71ec58e170a90b4ad798bb3fb86e48a9ed5b4d33` | 2026-12-17T06:10:03Z |
| 157 | `49989136179` | `verify/rknpu-a3b-nb-6.1.194` | success | `6b5c116ceb12d43def1ce07c5262518896539d1f` | 2026-12-17T06:06:44Z |
| 156 | `49989122599` | `verify/rknpu-a3b-nb-6.1.194` | success | `a350ee4e7e7e7a5adadfc7d7196407c7f84d6f7d` | 2026-12-17T06:06:38Z |
| 155 | `49952757747` | `work/rknpu-a2b-combined-ci-20261217` | success | `ac5f6e77aafd00ed32fea6b1c6cb483e7c7affe5` | 2026-12-17T01:41:07Z |
| 154 | `49952557986` | `work/rknpu-a2b-combined-ci-20261217` | failure | `8967fe2da3afe0ee5b6f94038e2b33c07e44d80b` | 2026-12-17T01:39:49Z |
| 153 | `49952470320` | `work/rknpu-a2b-combined-ci-20261217` | failure | `d65b4f15820fee37cabd781bf545f1d91a49f8f6` | 2026-12-17T01:39:12Z |
| 152 | `49952306434` | `work/rknpu-a2b-combined-ci-20261217` | failure | `71cb08f67d47eba25fbe63aab63d15618071334e` | 2026-12-17T01:38:04Z |
| 151 | `49950521397` | `work/rknpu-a2b-combined-ci-20261217` | failure | `77580e652daab8bd139528c929ee847bd4ede047` | 2026-12-17T01:25:51Z |
| 150 | `49950024051` | `work/rknpu-a2b-combined-ci-20261217` | failure | `ca78247922141aca522b1c2ca0da6f1c0ff225a0` | 2026-12-17T01:22:29Z |
| 149 | `49949713046` | `work/rknpu-a2b-combined-ci-20261217` | failure | `cd1e07169d5c008cf80dfe555a863dc22dff60bd` | 2026-12-17T01:20:26Z |
| 148 | `49949575417` | `work/rknpu-a2b-combined-ci-20261217` | failure | `f7fab04ebbc2f2f83f28fb19eea1ae4bd1574846` | 2026-12-17T01:19:32Z |
| 147 | `49935308874` | `work/rknpu-a2b-combined-ci-20261217` | success | `57fcadbe250bb0dfe45fb305ced619dfb2d55ddb` | 2026-12-16T23:49:17Z |
| 146 | `49812833603` | `work/rknpu-a2b-ci-20261216` | success | `f4edc62f8de2b0b06c6e5d870c3b31b9e3611d23` | 2026-12-16T13:53:50Z |
| 145 | `49779021547` | `work/rknpu-a3a-recovery-primitives-20261215` | success | `20dec14e53c9d3480e0ae57f2da9de1eee8835e4` | 2026-12-16T10:49:28Z |
| 144 | `49768925525` | `work/rknpu-a3a-recovery-primitives-20261215` | success | `efcbc1e37b4ab2048e65c246037e9c4332f5fc7d` | 2026-12-16T09:54:18Z |
| 143 | `49768902157` | `work/rknpu-a3a-recovery-primitives-20261215` | cancelled | `6980730c5b92987ceb7d00a6a835c0b5f7461001` | 2026-12-16T09:54:11Z |
| 142 | `49763967373` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `e2cb0f04fa2ad2f2f1b4ef41a636d2d53e127a7a` | 2026-12-16T09:27:11Z |
| 141 | `49763832299` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `29898ce923dc7c8a07d518bd1074472374023350` | 2026-12-16T09:26:27Z |
| 140 | `49763803248` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `56e8f04cdef9c8c58f4f28978d382924461359da` | 2026-12-16T09:26:18Z |
| 139 | `49763755546` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `9bb546188f4df84308426306d2da5b5fb7a99425` | 2026-12-16T09:26:02Z |
| 138 | `49763640541` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `9b18d7fb64894ba54ef9f0ba67a73307443f0fc6` | 2026-12-16T09:25:25Z |
| 137 | `49763280429` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `75913dd5f1f2b3ebc82c1639a6b42789f12378da` | 2026-12-16T09:23:28Z |
| 136 | `49763156825` | `work/rknpu-a3a-recovery-primitives-20261215` | cancelled | `1d1645bec88bd9d4a499c3f6f782cfe82a8b4245` | 2026-12-16T09:22:47Z |
| 135 | `49763113399` | `work/rknpu-a3a-recovery-primitives-20261215` | cancelled | `33b93237c826dfd16141a1c6b81c9b2c80f0d334` | 2026-12-16T09:22:33Z |
| 134 | `49756193998` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `c6d6704278dd9d3d9b6a171f923ac4d78474fef7` | 2026-12-16T08:43:41Z |
| 133 | `49753866698` | `work/rknpu-a3a-recovery-primitives-20261215` | cancelled | `a7f23322675291783f4c54e03b139bc4c264dfbd` | 2026-12-16T08:30:03Z |
| 132 | `49753840158` | `work/rknpu-a3a-recovery-primitives-20261215` | cancelled | `ce459ef637f3f7cfcad7c226a2e87990022590ce` | 2026-12-16T08:29:54Z |
| 131 | `49753799696` | `work/rknpu-a3a-recovery-primitives-20261215` | success | `09fbb2ccb805ad6babca8d6c0e3545c9be227e54` | 2026-12-16T08:29:40Z |
| 130 | `49749100894` | `work/rknpu-a3a-recovery-primitives-20261215` | success | `d29400d1bfdd3a0f3614bb17dd9c24655b51f66a` | 2026-12-16T08:01:14Z |
| 129 | `49698137966` | `work/rknpu-a3a-recovery-primitives-20261215` | success | `18a170b0da691f9f40793c54a83ff701050ef0c3` | 2026-12-16T02:03:40Z |
| 128 | `49698132790` | `work/rknpu-a3a-recovery-primitives-20261215` | cancelled | `9fa8562c8d25b41e520bd55cfe8b5e560d8a0ffe` | 2026-12-16T02:03:38Z |
| 127 | `49697260112` | `work/rknpu-a3a-recovery-primitives-20261215` | cancelled | `5b0374f75beda5dd36b89a8cde72fdc252284cb5` | 2026-12-16T01:57:37Z |
| 126 | `49697227078` | `work/rknpu-a3a-recovery-primitives-20261215` | cancelled | `e0362aaa26b7c4acbb72fddb78fffb79bbbcb1d0` | 2026-12-16T01:57:23Z |
| 125 | `49697222015` | `work/rknpu-a3a-recovery-primitives-20261215` | cancelled | `e4886d32e03c8c1228c7a7c502ef67ae8143eb0f` | 2026-12-16T01:57:20Z |
| 124 | `49693830134` | `work/rknpu-a3a-recovery-primitives-20261215` | success | `74d6dae6a0dfc33867426af4adfbf2d033becfd4` | 2026-12-16T01:33:50Z |
| 123 | `49693807913` | `work/rknpu-a3a-recovery-primitives-20261215` | cancelled | `6d3dea83a6c135ef2a97f6c69b9d97bb069989ee` | 2026-12-16T01:33:40Z |
| 122 | `49687972592` | `work/rknpu-a3a-recovery-primitives-20261215` | success | `31f79193de665e4ef23e969393b631de5168fcce` | 2026-12-16T00:55:22Z |
| 121 | `49687851943` | `work/rknpu-a3a-recovery-primitives-20261215` | cancelled | `221e72ed7e1e779717598ae08b631ff39296e459` | 2026-12-16T00:54:36Z |
| 120 | `49687837328` | `work/rknpu-a3a-recovery-primitives-20261215` | success | `19cd546a7020fd9daee2c5202642d51d56f53a8a` | 2026-12-16T00:54:31Z |
| 119 | `49562108520` | `work/rknpu-a3a-recovery-primitives-20261215` | success | `4c441d997eebdeb14c2b7c907889d655150a30d8` | 2026-12-15T14:23:00Z |
| 118 | `49562061709` | `work/rknpu-a3a-recovery-primitives-20261215` | cancelled | `19ee55821a4d0040794940d58f078435959e6308` | 2026-12-15T14:22:47Z |
| 117 | `49561823097` | `work/rknpu-a3a-recovery-primitives-20261215` | cancelled | `75257db9c7f29bbbabbf707394a749c94fbf208e` | 2026-12-15T14:21:38Z |
| 116 | `49561815294` | `work/rknpu-a3a-recovery-primitives-20261215` | cancelled | `bd1f1899320704f827bf2fb83b14249f5965f407` | 2026-12-15T14:21:36Z |
| 115 | `49561583166` | `work/rknpu-a3a-recovery-primitives-20261215` | success | `ddde3f104520fdbe0a387531fe41c2b8645254ea` | 2026-12-15T14:20:29Z |
| 114 | `49561575298` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `182e6c412ace432d636395245c88409bfb2c3346` | 2026-12-15T14:20:27Z |
| 113 | `49561286845` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `d91758529169669a517d22711dcd1c9ac27e8e04` | 2026-12-15T14:19:04Z |
| 112 | `49561181022` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `453fd4067f99234929d7f02fd663cd033a0ff2d2` | 2026-12-15T14:18:33Z |
| 111 | `49560800797` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `c7b25ccb6de30f61f0451b1ea530bb2735cbb229` | 2026-12-15T14:16:44Z |
| 110 | `49560794318` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `71079b6f2244cdbcbae2fb53086eb2fc9ec99eca` | 2026-12-15T14:16:43Z |
| 109 | `49540836286` | `work/rknpu-a3a-recovery-primitives-20261215` | success | `51dac58db89adbac60fe3e7f64220ffe3a17618a` | 2026-12-15T12:33:00Z |
| 108 | `49540565373` | `work/rknpu-a3a-recovery-primitives-20261215` | success | `c75ad1dac1d816c6a87f8c180dbf5f1326b118ef` | 2026-12-15T12:31:29Z |
| 107 | `49540443085` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `edbaaa939f3fed0e72f4638648adf3b652df2955` | 2026-12-15T12:30:49Z |
| 106 | `49540415544` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `81e3c6aedd6aa330a1e8de2aa3c9869893781feb` | 2026-12-15T12:30:41Z |
| 105 | `49540251142` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `d32cfa4513ec02998a306d87953defd89c890e00` | 2026-12-15T12:29:50Z |
| 104 | `49540210288` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `21dd0e4344fdba7af96a8437194f9a3fcea9627b` | 2026-12-15T12:29:37Z |
| 103 | `49540150046` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `716f373faa0853f47ea25c9468708f118b80ae93` | 2026-12-15T12:29:15Z |
| 102 | `49540012869` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `e0490a6d83fb1e283af102abcf8e810352d89fd1` | 2026-12-15T12:28:28Z |
| 101 | `49539917410` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `88a31d284dd31901718d2793cf977882eac31438` | 2026-12-15T12:27:56Z |
| 100 | `49539893656` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `7df65bc9b9c688ad4d23acb322558a6af4507cab` | 2026-12-15T12:27:47Z |
| 99 | `49539814792` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `8f0b32c4b130a2c352395e8efae300a1223e9a74` | 2026-12-15T12:27:20Z |
| 98 | `49539652266` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `84d8379e7ad04024bb8f7218d990de44520b640c` | 2026-12-15T12:26:24Z |
| 97 | `49539398020` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `db61260c1fcc385bfe21c47d985f4126b7177bec` | 2026-12-15T12:25:01Z |
| 96 | `49539376689` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `0540fe09311f591308b0e1886bf01d943b54ecf5` | 2026-12-15T12:24:54Z |
| 95 | `49539258627` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `e3f64db4ceb56104e92115463e9ca6f3f3e81a5f` | 2026-12-15T12:24:14Z |
| 94 | `49539237314` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `36658fe455d5441c3d79df5aa5f5d66a57d84783` | 2026-12-15T12:24:07Z |
| 93 | `49539195692` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `52b14a7821459bec2696e92c0278ba80de7b4454` | 2026-12-15T12:23:53Z |
| 92 | `49539072831` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `ebd37ad0ae03fc3030a4927105a7f4fe28bff16a` | 2026-12-15T12:23:12Z |
| 91 | `49539041388` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `e273eb32de049a72dab997f47af6a963d357ec84` | 2026-12-15T12:23:02Z |
| 90 | `49538938247` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `e5448b041db62892f843039ebff10bd4a782e440` | 2026-12-15T12:22:27Z |
| 89 | `49538909064` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `798a518223a6937636abcf7aa33dfd94cdb72b30` | 2026-12-15T12:22:17Z |
| 88 | `49538799061` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `8053cf62f970af0a702859318e86ea83472d1e37` | 2026-12-15T12:21:41Z |
| 87 | `49538645241` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `a64e83bd132cdf5b7b52e50824d47c7e8a077a16` | 2026-12-15T12:20:49Z |
| 86 | `49538509840` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `19542ccbd6190483c583f9d03e0d734fd2da49ba` | 2026-12-15T12:20:06Z |
| 85 | `49538487345` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `132b5237c02355c8149d90dfee3f388903ce859d` | 2026-12-15T12:19:59Z |
| 84 | `49538465165` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `00efbc101bf24faacc560032086136737a0e559b` | 2026-12-15T12:19:51Z |
| 83 | `49538339355` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `fd2ed5af27bb531e6181af4124551c5a6d8bd3cf` | 2026-12-15T12:19:08Z |
| 82 | `49538204292` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `d7b20d2cae8e369ebece94c5b0ea07fe1bb95050` | 2026-12-15T12:18:21Z |
| 81 | `49538101254` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `24078fa859985634777d53489a8137e1f3d7e34c` | 2026-12-15T12:17:46Z |
| 80 | `49538070243` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `f671b960db6d8eb98b38c37e16a2806ce0ac82b4` | 2026-12-15T12:17:35Z |
| 79 | `49538048992` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `3143aaa628a680a090c9729a08d6cb15f7359050` | 2026-12-15T12:17:28Z |
| 78 | `49537956433` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `0f27a5c248be2735ffedd3d02d47e1cc3be404a6` | 2026-12-15T12:16:57Z |
| 77 | `49537919159` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `361e285fcff672b696e7648dcf69c6d32ffd0541` | 2026-12-15T12:16:44Z |
| 76 | `49537763381` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `c484636453c835df3f3bba43377da4042c60ff1d` | 2026-12-15T12:15:51Z |
| 75 | `49537733101` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `be2241fe41d63cba0d1e52313ffe2d1dacfe5ee7` | 2026-12-15T12:15:41Z |
| 74 | `49537643103` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `b28c9ef607834c8dc78a9e3c7d4a760f08055ce5` | 2026-12-15T12:15:11Z |
| 73 | `49537613086` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `220aa59fe093ce68f4c6f05c708f1428d83b2b47` | 2026-12-15T12:15:02Z |
| 72 | `49537532540` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `de94f68f40c8020a33cbcb4029f6147d35e9fb89` | 2026-12-15T12:14:33Z |
| 71 | `49537503533` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `ac4672253c6b4c84094c963fdc68673c7fadeaea` | 2026-12-15T12:14:23Z |
| 70 | `49537357244` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `61e5ab281bd39714d35a14cc7e9bf2f1dc4221f8` | 2026-12-15T12:13:33Z |
| 69 | `49537248076` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `0138fe901fbd03a253659335874a7a2f278adda4` | 2026-12-15T12:12:55Z |
| 68 | `49537205162` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `ea1b5bd6868403c785a6ac1711661812c07c4627` | 2026-12-15T12:12:40Z |
| 67 | `49537080099` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `97129ba4b482a6da0be66f8b5ac38f76be06b64a` | 2026-12-15T12:11:56Z |
| 66 | `49537049185` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `e1dacc8097f08300d1ff18f492ce293a89c25dff` | 2026-12-15T12:11:45Z |
| 65 | `49536924231` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `03c846a9be060d0576d1f4c7e48ee8f300074ea6` | 2026-12-15T12:11:02Z |
| 64 | `49536807751` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `8b1cc29f7e040b32bd3da74414270f46fb656f0c` | 2026-12-15T12:10:23Z |
| 63 | `49536738760` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `7418bcc23c00830bf81dd637508267f501a2290c` | 2026-12-15T12:10:02Z |
| 62 | `49536659250` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `a64f991b79b54144952a212f00746504dcac0756` | 2026-12-15T12:09:34Z |
| 61 | `49536550715` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `6e4a23cae3c743c75f2200c28d9e6bb55af7627a` | 2026-12-15T12:08:56Z |
| 60 | `49536437665` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `5dace73a7fb7a20aff7e2a900c16a26c26fd9649` | 2026-12-15T12:08:17Z |
| 59 | `49536415678` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `bf77f49ebc05ce2da0261b1481bcedbdb91716af` | 2026-12-15T12:08:10Z |
| 58 | `49536381033` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `172b7a6d2cb813546740502869414ce605965125` | 2026-12-15T12:07:58Z |
| 57 | `49536258593` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `41bded6a590804b3123569287a9cc4a4e5880c31` | 2026-12-15T12:07:16Z |
| 56 | `49536240021` | `work/rknpu-a3a-recovery-primitives-20261215` | cancelled | `6cb54fb8c3aad17fa6f69b7b26010c3d189adead` | 2026-12-15T12:07:09Z |
| 55 | `49536232417` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `963dbce9d8e991e607cd7ad1cdcc9c6bed274569` | 2026-12-15T12:07:07Z |
| 54 | `49536224735` | `work/rknpu-a3a-recovery-primitives-20261215` | cancelled | `1c210862a0f1497295a15e64ddaf0216a97861bd` | 2026-12-15T12:07:04Z |
| 53 | `49536216668` | `work/rknpu-a3a-recovery-primitives-20261215` | cancelled | `fd452956544863a4e3df180af4d334898547f0bd` | 2026-12-15T12:07:02Z |
| 52 | `49536209014` | `work/rknpu-a3a-recovery-primitives-20261215` | cancelled | `be213212b68baaa319e38cc2684c274fa28615d7` | 2026-12-15T12:06:59Z |
| 51 | `49536200977` | `work/rknpu-a3a-recovery-primitives-20261215` | cancelled | `872d457c3028591092e7ff0c249e5dabbd5b9407` | 2026-12-15T12:06:56Z |
| 50 | `49536194549` | `work/rknpu-a3a-recovery-primitives-20261215` | cancelled | `8edd465001d5a824772eb1e0d52c88ac2312ff25` | 2026-12-15T12:06:54Z |
| 49 | `49536185979` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `6ff5f4f76f50ba89a1bd87a865f61f98d51690c4` | 2026-12-15T12:06:51Z |
| 48 | `49536114051` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `37fc4d7ffce603edd9d4407a260f6f3bf1084408` | 2026-12-15T12:06:26Z |
| 47 | `49535999849` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `501464f29895f57eeab24892c112c537d3b03594` | 2026-12-15T12:05:48Z |
| 46 | `49535806524` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `09076edeb1cceb566fb5372477df59b6b9ae17be` | 2026-12-15T12:04:44Z |
| 45 | `49535558558` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `d51975c23959a02260439fdddd874e4fbd2c7499` | 2026-12-15T12:03:19Z |
| 44 | `49535386221` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `c150913ed62f8f7025e032f7b94e86cd01e4b37c` | 2026-12-15T12:02:19Z |
| 43 | `49535313162` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `6a3b2f68e8969189dc764910c5ec14adb7d28b92` | 2026-12-15T12:01:55Z |
| 42 | `49534543364` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `3f6fc94b69b7790a0a5b3830725b7cc447e1eda5` | 2026-12-15T11:57:33Z |
| 41 | `49534288932` | `work/rknpu-a3a-recovery-primitives-20261215` | cancelled | `b119ccc3c20c1adc6531205df0f31da7df69c46c` | 2026-12-15T11:56:02Z |
| 40 | `49534149323` | `work/rknpu-a3a-recovery-primitives-20261215` | cancelled | `1aa9aced9038448c5f6c92ad7fd16209b3a27962` | 2026-12-15T11:55:13Z |
| 39 | `49533727406` | `work/rknpu-a3a-recovery-primitives-20261215` | cancelled | `771406d07f23095c7870d5ca57dbdc637149b10a` | 2026-12-15T11:52:46Z |
| 38 | `49533663598` | `work/rknpu-a3a-recovery-primitives-20261215` | cancelled | `a35d64f0f2e0315489775522401effa0ba3fc67e` | 2026-12-15T11:52:23Z |
| 37 | `49533652924` | `work/rknpu-a3a-recovery-primitives-20261215` | cancelled | `73fa19b516d66eeb8f73a8d920d4c0ed6729c092` | 2026-12-15T11:52:19Z |
| 36 | `49533435141` | `work/rknpu-a3a-recovery-primitives-20261215` | cancelled | `f2f5451a5075b75a2fbe3d0a6644f26359466129` | 2026-12-15T11:51:04Z |
| 35 | `49533370972` | `work/rknpu-a3a-recovery-primitives-20261215` | cancelled | `d4494c0987a2dd133b660d2a3609034d167b9958` | 2026-12-15T11:50:41Z |
| 34 | `49533183303` | `work/rknpu-a3a-recovery-primitives-20261215` | cancelled | `3ab50c093960e70de20ff120b074a5925f56e9cb` | 2026-12-15T11:49:39Z |
| 33 | `49529088527` | `work/rknpu-a3a-recovery-primitives-20261215` | success | `77505c03032643d341b3847516fd5668f15628f1` | 2026-12-15T11:25:42Z |
| 32 | `49529045734` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `d462288c91fbc4d6f219fce364a6a2ce9a6e5d74` | 2026-12-15T11:25:28Z |
| 31 | `49528868269` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `243110e3db754ab2db6b98a0ec65dde102600ea8` | 2026-12-15T11:24:24Z |
| 30 | `49528745216` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `a86c275f62a4069245c7d0f5d3c139a7f960e035` | 2026-12-15T11:23:41Z |
| 29 | `49528619632` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `7a2bd4575884b27b9611f9195b8eca2852e3d30c` | 2026-12-15T11:22:58Z |
| 28 | `49528546801` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `ac74921fedd8631cbf9996079a45170fe94bdfcc` | 2026-12-15T11:22:34Z |
| 27 | `49528387482` | `work/rknpu-a3a-recovery-primitives-20261215` | failure | `a08df281585f20a8610db25c9b7b0774837e8300` | 2026-12-15T11:21:39Z |
| 26 | `49513911309` | `main` | success | `dd361153f8d3f9248d15d54f048d161628d25eb9` | 2026-12-15T10:01:08Z |
| 25 | `49513600030` | `main` | cancelled | `0339f7992556cf11d65be377f291326eb858ba01` | 2026-12-15T09:59:33Z |
| 24 | `49513579086` | `main` | cancelled | `fb941522b797bd3197b20e96dc685c610dce1f59` | 2026-12-15T09:59:25Z |
| 23 | `49513500004` | `main` | cancelled | `c823f1c6fcbabdb368f1e96a19b3c0018d865e43` | 2026-12-15T09:58:58Z |
| 22 | `49510408061` | `main` | success | `6260fdd1a355607cd61ff682dd8e1bdf3a39afdd` | 2026-12-15T09:41:44Z |
| 21 | `49510368318` | `main` | failure | `6220c31ea1b04931999f563e4f174e9be2796f7d` | 2026-12-15T09:41:29Z |
| 20 | `49510109527` | `main` | failure | `f2e46fca976eb9a1bae0dc5a4b20ecc6c535a363` | 2026-12-15T09:40:05Z |
| 19 | `49270160649` | `fix/rknpu-drm-date-null` | success | `9bea49f5b32cdc046d87c26221626845d5c2767c` | 2026-12-14T10:56:16Z |
| 18 | `49270046760` | `fix/rknpu-drm-date-null` | failure | `d430f99860272fb343f5dce1d629a11ef9499a1b` | 2026-12-14T10:55:37Z |
| 17 | `49107788568` | `main` | success | `5907d12f21b594cd700c12dbd08d3f279853b2e3` | 2026-12-13T12:10:00Z |
| 16 | `49107683839` | `main` | failure | `d84698fe4dbd1190380b9f9a48ffc1917ddc9074` | 2026-12-13T12:08:50Z |
| 15 | `49107594418` | `main` | failure | `9e4f502556b21e5a68488c998ae8f8a8f0969f3b` | 2026-12-13T12:07:51Z |
| 14 | `49107451246` | `main` | failure | `9e4f502556b21e5a68488c998ae8f8a8f0969f3b` | 2026-12-13T12:06:18Z |
| 13 | `49107261335` | `main` | failure | `c64cd3b8fb99932fe04d081d27d01cff8ebb8506` | 2026-12-13T12:04:19Z |
| 12 | `49107249670` | `main` | cancelled | `9a8cea081b932fd719c00584f9dddffff5d4006f` | 2026-12-13T12:04:11Z |
| 11 | `49104447980` | `main` | failure | `836d6bcb450a2a0cde4749449fdb2d43a0e5d069` | 2026-12-13T11:33:53Z |
| 10 | `49098838884` | `main` | failure | `ed47292c7099d398e0bfb8bb48acff5a348acc3a` | 2026-12-13T10:33:11Z |
| 9 | `49098641937` | `main` | failure | `5a232599d3b4193678a7b302d958a23b8931c3d9` | 2026-12-13T10:31:04Z |
| 8 | `49096695453` | `main` | success | `50aa41b02dd0dd0ec6d4eb8878246832d0bfb7b6` | 2026-12-13T10:10:13Z |
| 7 | `49096225540` | `main` | failure | `032150cfea261f5b027b4c9bee6d02630e8678d4` | 2026-12-13T10:05:06Z |
| 6 | `49095686324` | `main` | failure | `5a561e8c0d95e2b982c96185825ca899c093d3c3` | 2026-12-13T09:59:38Z |
| 5 | `49095517445` | `main` | failure | `3dccb0e580e75c849d336d45a36969a616163126` | 2026-12-13T09:57:43Z |
| 4 | `49095203743` | `main` | failure | `a798c815f4ea72b8907be3f5bed87f7ef7b7c4f7` | 2026-12-13T09:54:11Z |
| 3 | `49095002534` | `main` | failure | `a798c815f4ea72b8907be3f5bed87f7ef7b7c4f7` | 2026-12-13T09:51:54Z |
| 2 | `49094740826` | `main` | failure | `a798c815f4ea72b8907be3f5bed87f7ef7b7c4f7` | 2026-12-13T09:49:05Z |
| 1 | `49094347301` | `main` | failure | `84e1fb32efab8b804e228f6c1fa86c10a91f5cd1` | 2026-12-13T09:44:51Z |

## .github/workflows/test-rknpu-pr3-l2-6.1.194.yml

PR #3 L2 validation bound to NB #44 6.1.194 (archived workflow)

Count: 2; conclusions: failure=2.

| Run | Run ID | Branch | Conclusion | Commit SHA | Created (UTC) |
|---:|---:|---|---|---|---|
| 2 | `50214380166` | `main` | failure | `b317daa93c53a28f5ddd708970ddbd0652f005ca` | 2026-12-18T03:05:04Z |
| 1 | `50213667343` | `main` | failure | `afc5dbb6fd8134a936f7162faf7bbe646f6efed9` | 2026-12-18T02:59:46Z |

## .github/workflows/package-panther-x2-npu-tf-image.yml

Legacy TF image concatenation/package experiments (archived workflow)

Count: 16; conclusions: success=2, failure=14.

| Run | Run ID | Branch | Conclusion | Commit SHA | Created (UTC) |
|---:|---:|---|---|---|---|
| 16 | `49214978535` | `main` | success | `a87db85ba846d38a44e8a25ce8e58126e4cc83b4` | 2026-12-14T04:49:34Z |
| 15 | `49213035162` | `main` | success | `0f661cbdd9a14b71a9f8a4f3668185877ce8c5d0` | 2026-12-14T04:32:37Z |
| 14 | `49212138507` | `main` | failure | `347d48fc38970e24f6dcce7b1485f12e2e01f82b` | 2026-12-14T04:25:03Z |
| 13 | `49211498759` | `main` | failure | `42a1ef3e262ab7328db573eed5842cdd4e72b8c8` | 2026-12-14T04:19:42Z |
| 12 | `49211068767` | `main` | failure | `605d853b1cabdbce232535d2a1b116e0eed99645` | 2026-12-14T04:16:06Z |
| 11 | `49210828873` | `main` | failure | `7aeecd390e5031d734f4bec0cb44a4db5e0ca5be` | 2026-12-14T04:14:09Z |
| 10 | `49210812177` | `main` | failure | `ec02238c872ff5235feab96fdf9c7bf418a35bcb` | 2026-12-14T04:14:01Z |
| 9 | `49210524235` | `main` | failure | `4d9bde5ee01c6dd3a04235bf05cab4dd1ddc9394` | 2026-12-14T04:11:36Z |
| 8 | `49210248758` | `main` | failure | `5d1aa32ff8c1400bce5e4efeaffca344afcd988c` | 2026-12-14T04:09:20Z |
| 7 | `49210232035` | `main` | failure | `2f0d5f2847a52a336af907dd86539c2c4756aa5a` | 2026-12-14T04:09:11Z |
| 6 | `49210167185` | `main` | failure | `b912f0ea437db4405953fff1333aa19a2c42c6e9` | 2026-12-14T04:08:37Z |
| 5 | `49210125848` | `main` | failure | `076e4a31c26041fa8f5bfa90206c5145fbd09709` | 2026-12-14T04:08:16Z |
| 4 | `49210037091` | `main` | failure | `64a0b1d05a8b5173cae29ef8ca151f9c8ef8f8e8` | 2026-12-14T04:07:30Z |
| 3 | `49210014205` | `main` | failure | `022f3a88cb2a63d105988ff8109f68ac8dca09f6` | 2026-12-14T04:07:18Z |
| 2 | `49209584647` | `main` | failure | `fa2b7b041f7d29b0379eea54f744899bc0f56fad` | 2026-12-14T04:03:34Z |
| 1 | `49209085944` | `main` | failure | `4426c7d5628959e0a4acfb01fc32be874467378b` | 2026-12-14T03:59:21Z |

## .github/workflows/validate-panther-x2-npu-6.1.195-kernel-module-only.yml

Superseded 6.1.195 kernel-module-only validation stub (archived workflow)

Count: 4; conclusions: success=1, failure=2, cancelled=1.

| Run | Run ID | Branch | Conclusion | Commit SHA | Created (UTC) |
|---:|---:|---|---|---|---|
| 4 | `50310560915` | `fix/npu-workflow-gates-20261218` | success | `d10f1e42d29bc26a31e49435779e528b6776aba8` | 2026-12-18T14:00:39Z |
| 3 | `50301811336` | `fix/npu-workflow-gates-20261218` | failure | `7fd40e85fa32e76999b405fd5efb734857d08d95` | 2026-12-18T13:08:37Z |
| 2 | `50294306679` | `fix/npu-workflow-gates-20261218` | cancelled | `13f810a477c7b5d4eb0fc97c52934d7da5ad1832` | 2026-12-18T12:22:06Z |
| 1 | `50294293070` | `fix/npu-workflow-gates-20261218` | failure | `04b57ff1aeba07ba4af4af10993c31dfd175f362` | 2026-12-18T12:22:02Z |

## .github/workflows/validate-panther-real-kernel-source-snapshot.yml

NB-era real kernel source snapshot validation (archived workflow)

Count: 1; conclusions: success=1.

| Run | Run ID | Branch | Conclusion | Commit SHA | Created (UTC) |
|---:|---:|---|---|---|---|
| 1 | `50240498282` | `main` | success | `f345e3ee9e4356f05a36cfc80ca77a62183c220f` | 2026-12-18T06:30:19Z |

## Known NB base-build Artifacts (Runs #44–83)

Successful NB base-build iterations retained historical image/deb/audit artifacts. They are not promoted to NC input:

| NB build run | Run ID | Image Artifact | DEB Artifact | Audit Artifact |
|---:|---:|---:|---:|---:|
| 44 | `49060568694` | `16656182204` | `16656840085` | `16656685525` |
| 51 | `49511169237` | `16869121416` | `16869470888` | `16869620616` |
| 61 | `50076135229` | `17131614445` | `17130909686` | `17133160966` |
| 62 | `50076174215` | `17138111197` | `17136787740` | `17136842867` |
| 70 | `50240087541` | `17203074967` | `17203304053` | `17203543280` |
| 71 | `50247265933` | `17208245922` | `17207817903` | `17207097619` |
| 74 | `50247836697` | `17211292662` | `17211074110` | `17211357297` |
| 78 | `50267137027` | `17217276518` | `17216902638` | `17216584144` |

Failure-log Artifacts captured from the 6.1.194 PR3 validation branch: Run #63 `17193035404`, #64 `17192243410`, #65 `17192714052`, and #69 `17196500848`. Other failed/cancelled build attempts generally produced no retained artifact. Artifact availability is the state observed at inventory time; GitHub retention can expire later.

## Disposition

- NB build #44 is the only accepted NB hardware baseline. Later successful NB build artifacts are retained as historical NB outputs, not NC dependencies.
- NB build #45–83 and all archived NPU RootFS / RKNPU 6.1.194 / PR3 L2 / TF-image workflow runs are historical experiments. Their failures and cancellations are not to be migrated into NC.
- Old workflow YAMLs are preserved under `docs/archive/2026-12/nb44-followup-workflows/`; NPU scripts/tests are preserved under `docs/archive/2026-12/nb44-followup-implementation/`.
- Do not rerun these workflows to recover artifacts or repeat experiments. NC must build from its own pinned 6.1.195 Kernel, Armbian Framework, RKNPU source, system-owned board DTS, and independent provenance/cache identity.


## Additional historical NPU experiment Artifacts

These are representative retained artifacts from archived 6.1.194 experiment workflows. They are evidence of those historical attempts only; they are not NC build inputs.

| Workflow | Run | Run ID | Artifact ID | Artifact name |
|---|---:|---:|---:|---|
| NB 6.1.194 RKNPU module/L2 | #188 | `50078133141` | `17127469742` | `rknpu-migration-panther-nb-6.1.194-build-evidence` |
| NB 6.1.194 RKNPU module/L2 | #186 | `50075500590` | `17126901977` | `rknpu-migration-panther-nb-6.1.194-build-evidence` |
| NB 6.1.194 RKNPU module/L2 | #180 | `50048922726` | `17114380972` | `rknpu-migration-panther-nb-6.1.194-build-evidence` |
| NB 6.1.194 RKNPU module/L2 | #164 | `49999334706` | `17090508038` | `rknpu-migration-panther-nb-6.1.194-build-evidence` |
| NB 6.1.194 A2B combined | #155 | `49952757747` | `17070891296` | `rknpu-nb-6.1.194-real-config-modpost` |
| NB 6.1.194 A2B combined | #155 | `49952757747` | `17070446125` | `rknpu-a2b-combined-synthesized-source` |
| NB 6.1.194 A2B combined | #155 | `49952757747` | `17070111744` | `rknpu-a2b-combined-exact-driver-sources` |
| NB 6.1.194 RKNPU module/L2 | #26 | `49513911309` | `16868479637` | `rknpu-nb-6.1.194-real-config-modpost` |
| Legacy NPU TF image package | #16 | `49214978535` | `16718397459` | `panther-x2-nb-6.1.194-NPU-TF-ETCHER-IMAGE` |
| Legacy NPU TF image package | #15 | `49213035162` | `16717677340` | `panther-x2-nb-6.1.194-NPU-TF-ETCHER-IMAGE` |

The artifacts listed above were available at inventory time. They remain historical validation outputs; the current NC pipeline rebuilds from its own 6.1.195 source pins and does not download or reuse them.
