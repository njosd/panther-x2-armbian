# G6-B trace controller implementation and PREPARE-ONLY workflow integration

- Date: 2026-12-01
- Branch: `project-g6-b-tx-diagnostics`
- Status: controller source implemented; host BusyBox ash validation PASS; PREPARE-ONLY build integration prepared but not executed
- Device access: none
- Scope: repository code and CI configuration only

## 1. Implemented source

Added:

- `scripts/panther-x2-g6-b-trace/g6b-trace.sh`
- `scripts/panther-x2-g6-b-trace/busybox.config.fragment`

The BusyBox overlay is G6-B-specific and adds only:

- `CONFIG_UMOUNT=y`
- `CONFIG_RMDIR=y`

The shared G6-A BusyBox fragment is unchanged. This prevents G6-B trace cleanup requirements from silently changing the G6-A baseline.

## 2. Controller command model

The script is not called from `/init`. With no arguments it displays help only.

| Command | Intended phase | Behaviour |
|---|---|---|
| `help` / no arguments | Any | Help only |
| `status` | Read-only | Report tracefs mount, tracing_on and RAM-ledger markers |
| `inspect` | N3 | Read target event formats, buffer size and per-CPU stats |
| `mount` | N3 | Create the tracefs mountpoint if necessary and mount tracefs |
| `register` | N4 | Set the five pre-reviewed filters and register four candidate probes; leave all disabled |
| `start` | N7 | Reset the trace buffer, snapshot per-CPU stats, enable seven events and write BEGIN |
| `stop` | N7 | Write END, stop tracing and disable only events enabled by this script |
| `capture` | N7 | Read non-consuming `trace` and save before/after per-CPU stats under `/tmp` |
| `cleanup` | Phase exit | Remove only resources recorded in this script's RAM ledger, then unmount its tracefs |

The script never invokes either sender. The single-frame sender remains a separate manual command after iMac capture readiness and a separate N7 authorization.

## 3. Resource ownership and failure handling

The controller implements these safeguards:

- Mount ownership is recorded before attempting the mount. It refuses to adopt an existing mount or unmount a mount it did not create.
- A mountpoint is removed only if the script created it and it is empty.
- Before registration/start, it requires global `tracing_on=0` and all event enable files to be zero. It refuses pre-existing target filters and a pre-existing `g6b` probe group.
- Filters, probes, enabled events and tracing-session state are recorded in separate files under `/tmp/g6b-trace-state`.
- Resource ownership is recorded before each state-changing write. If a write fails, the controller attempts a narrow rollback; if rollback/readback is uncertain, it retains the ledger and refuses to claim cleanup success.
- Partial probe registration rolls back in reverse order. Cleanup uses exact probe names and checks that the corresponding event directory disappears.
- Filters are cleared only if their current value still matches the exact expression this script installed; an externally changed filter is not overwritten.
- Event enable/disable writes are read back before ownership markers are cleared.
- A successful BEGIN establishes a trace-session marker. Cleanup refuses to unmount until capture has been completed, preserving evidence.
- Cleanup refuses to unmount during an externally owned tracing session or while any global event remains enabled.
- Trace and stats remain under `/tmp`; no persistent filesystem or block device is accessed. Hashing and pcap verification remain on the iMac.

The initial event/probe set is unchanged from N2: seven static events and four fixed candidate probe points. No function tracer, extra event family, ethtool, or general tracing toolchain was added.

## 4. PREPARE-ONLY build integration prepared

Updated `.github/workflows/build-panther-x2-g6-b-initramfs.yml` to:

1. Merge the unchanged G6-A BusyBox base fragment with the new G6-B-only overlay.
2. Require the `umount` and `rmdir` applets in the built applet list and include their symlinks in the initramfs.
3. Reuse the existing G0.5 `panther-abcd-tx` source and compile a static AArch64 binary.
4. Include `g6b-trace.sh` and `panther-abcd-tx` in the initramfs, without adding a call from `/init`.
5. Add BusyBox ash syntax checks for the trace script and QEMU `--self-test` for the sender.
6. Verify the extracted CPIO contains the exact script and sender and record them in the artifact checksums/manifest.

The old `g6b-tx-once` remains available for `--check-only`; it is not the runtime sender.

Updated `.github/workflows/package-panther-x2-g6-b-tf-image.yml` to require a manually supplied successful G6-B initramfs workflow run ID, verify the downloaded artifact's SHA256 manifest, and include the new sender/controller evidence in the PREPARE-ONLY image package. The packaging workflow is manual-only.

Neither workflow was dispatched for a build. The build workflow is prepared, not executed.

## 5. Validation actually completed

Host-only GitHub Actions workflow:

- Workflow: [G6-B trace controller shell validation](https://github.com/njosd/panther-x2-armbian/actions/workflows/test-panther-x2-g6-b-trace.yml)
- Latest script revision checked: `07c5d100a10bd9daa12bc54393946a14e9a02860`
- Run: [46580140980](https://github.com/njosd/panther-x2-armbian/actions/runs/46580140980)
- Result: PASS

The job installed BusyBox only on the disposable GitHub runner and performed:
- `busybox ash -n` syntax validation;
- default invocation (help), explicit help, read-only status, and invalid-command exit-code smoke tests;
- static assertions for clean-ledger return semantics, ownership, capture-before-cleanup, external tracing and uncertain tracing-enable failure paths.

No tracefs mount, event/probe registration, tracing enable, interface change, sender execution or packet transmission occurred.

## 6. Not yet validated

The following remain explicitly unverified:

- No stateful tracefs lifecycle test has been run; the actual `mount/register/start/stop/capture/cleanup` commands have not been executed against tracefs.
- No ARM64 BusyBox rebuild, QEMU CPIO assembly test, or ABCD sender QEMU self-test has yet been run through the updated G6-B build workflow.
- The updated G6-B initramfs artifact has not been built. The currently existing G6-B image/artifact therefore still lacks this controller, the two cleanup applets and the ABCD sender.
- The Etcher-ready G6-B image has not been repackaged.
- No SU08G media has been written.
- No Panther runtime inspection or tracefs/debugfs mount has occurred.
- The N3 runtime event format, platform device filter value and probe availability still require the separately authorized N3/N4 process.

## 7. Current gate and next action

- N2 remains COMPLETE (offline design).
- The trace controller is now implemented and its ash syntax/read-only smoke tests pass.
- The G6-B PREPARE-ONLY build/package workflows are prepared but not executed.
- N3 remains HOLD. Do not use the existing G6-B image for N3 because it does not contain the new cleanup applets/controller.

**Next action requiring approval:** run the G6-B PREPARE-ONLY initramfs build workflow only. This is a GitHub Actions build of BusyBox/initramfs/sender/script; it does not flash a card or access Panther. The Etcher-image packaging workflow and any SU08G write remain separate actions and are not authorized by this report.

No hardware operation, packet send, interface transition, tracefs/debugfs mount, probe registration, persistent storage write, image build or image flash was performed in this implementation step.
