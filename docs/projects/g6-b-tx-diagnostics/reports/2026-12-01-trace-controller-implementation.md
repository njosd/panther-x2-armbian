# G6-B trace controller implementation and PREPARE-ONLY workflow integration

- Date: 2026-12-01
- Branch: `project-g6-b-tx-diagnostics`
- Status: controller source implemented; host BusyBox ash validation PASS; PREPARE-ONLY initramfs and Etcher package build PASS; N3/N4 runtime validation subsequently completed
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

Both workflows were subsequently executed successfully. G6-B initramfs run `46612114431` (artifact `15468551902`, SHA256 `ecae4c2cf54d96046db22ff12f973da79bfec562924a13e381bdfeb1f6cf2838`) built the static sender and trace controller. The workflow unpacked the generated CPIO and used `cmp` to verify `/bin/panther-abcd-tx` exactly matched the build output, then ran the sender `--self-test` from the extracted CPIO under QEMU. Sender ELF SHA256: `e0f29848bd4bb8378e3925ac1214731dff987a0b3d5fc2d8fe1fe6fe657bc9f9`; source SHA256: `7aeea423d9eefcb7837f3323f65bd1273cb869815c746d2941d18729a901845d`.

The manual Etcher packaging workflow also completed: run `46630546461`, artifact `15478507555`, ZIP SHA256 `a715fdd60e3ddecd5fdef03f468aad2f56eb604c209ed3e908b366ce7d7dd5c1`. Its logs verified the downloaded initramfs artifact SHA256 manifest, required `panther-abcd-tx` and trace-controller files/self-test outputs, and the G6-B manifest's explicit rule that runtime single-frame sending requires separate confirmation. The package changes only the G6-B uInitrd over the verified G6-A image baseline; it does not imply the image was written to SU08G.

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
- Stateful tracefs controller lifecycle was not validated by the CI build; N3/N4 were instead manually executed and verified on the target as separately authorized operations.
- The Etcher-ready image has been built but no SU08G write is implied by the artifact.
- No claim is made that `panther-abcd-tx` has been executed on Panther or that any physical Ethernet frame has been transmitted.
- N5 sender packaging and offline self-test are complete; N6 peer capture fixture and N7 runtime send remain separate.

## 7. Current gate and next action

- N2 remains COMPLETE (offline design).
- The trace controller is now implemented and its ash syntax/read-only smoke tests pass.
- The G6-B PREPARE-ONLY initramfs and Etcher packaging workflows are COMPLETE.
- N3 and N4 runtime operations have since completed under separate user authorization; see their runtime reports.
- N5 sender/frame-correlation preparation is COMPLETE; N6 iMac capture-fixture preparation is the next task.
- SU08G write and any Panther sender execution remain separately gated. N7 single-frame transmission requires explicit authorization after N6 readiness.

No SU08G media write or Panther sender execution occurred in the build/package workflows.
