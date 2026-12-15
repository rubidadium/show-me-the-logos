# District Notification Replay: first native test build

`show-me-the-logos.asi` is the standalone Windows x64 C++ VISE plugin, previously named `DistrictNotificationReplay.asi`. No Luau scripts, Cheat Engine, Ghidra, manual addresses, save editing or other injection tools are required. The internal CMake target and `DNR:` log prefix retain their original names.

**Status: local synthetic tests passed, and the user reports raw district replay works in-game with no reproducible mod compatibility issues found.** The Custom Radio report was a false alarm associated with VISE's native plugin reload switching its data root to `.vise-hot`; it is not a confirmed hook conflict. This does not establish complete discovery/persistence or chapter-by-chapter regression coverage. No game was launched, no running game process was accessed, and no installed game files or mods were changed by the implementation/investigation tools. Install/uninstall scripts are available in the development package.

## Testing this build

The built artifact is `build/RelWithDebInfo/show-me-the-logos.asi`; a copy plus setup scripts is in `dist/show-me-the-logos-0.1.1-dev/` and its corresponding ZIP. Only the ASI is needed at runtime. The PDB stays in the build directory. Your inspected installation is VISE 0.5.2 beside `vodka.exe`, with `plugins_dir='plugins'` and `enable_plugin_watch=false`.

Exit/restart the game before adding/updating/removing it. All CE patches must be disabled or cleared by restarting. Do not enable the CE prototype simultaneously. Use an offline single-player session with a disposable or backed-up save. Do not hot reload: the plugin pins itself and keeps its hooks/arena alive until process exit. No config or live toggle is provided.

Search `vise.log` next to `vodka.exe` for `DNR:`. Successful installation is explicitly reported as:

```text
DNR: installed v0.1.1-dev A/B/C/D/E; ... 48 districts; restart required to remove.
```

`loaded` and `waiting` alone do not mean hooks installed. A validation refusal leaves all sites untouched; keep the log rather than bypass validation. Diagnostic counters are cumulative and logged about every five seconds. Last hashes are approximate concurrent snapshots, not complete event traces.

| Test | Expected outcome |
|---|---|
| Already-discovered Ambrosia, exit and reenter twice | Original decorative title on both entries; B skips increase |
| Other districts, especially Hamlet and Key Lento | Repeat titles when vanilla eligibility allows |
| Genuine first discovery | Original discovery/fog/progress, B original path, persistence after reload |
| Stationary and rapid boundary recrossing | No stationary spam; respect vanilla gates |
| Normal driving and high-speed deferral | No timer/threshold bypass; D may increase |
| Chapter 1 driveway, loading, another chapter | Preserve gating; Key Lento may require leaving the driveway |
| Non-whitelisted locations | Original behavior with no replay override |

Logs mirror v3: A reads/already/overrides, B attempts/skips/original, C rejects, D defers, E fallback, plus last hashes. A rising without B indicates a later gate; it does not establish timing as the cause. `98D3A2E8` is intentionally unmatched. Title submissions are not counted; confirm the actual title visually. Preserve `vise.log` before relaunching. For a discrepancy, note route, district, chapter/save, discovery status, visual result and corresponding DNR lines. Stop testing on a crash or changed discovery behavior.

## SDK and compatibility

The installed `vise-bundle.json` reports version 0.5.2, target 1.0.2.1, manifest ABI 1.1. Matching upstream source is tag `v0.5.2`, commit `81f76bf3e4a48b5b092cae2b6a53da9c9bdb5ca2`:

https://github.com/letilav0/VISE/tree/v0.5.2

That source's header exposes ABI 1.6 and `target_image` from ABI 1.2. The plugin checks the actual host table's size/major/minor and required pointers, requiring only the ABI 1.2 prefix. It does not infer APIs from the manifest. A host that really lacks the target-image slot is refused. CMake pins hashes of the SDK headers and reused suspension source.

Documented plugin init, tick, target-image, logging and shutdown callbacks provide lifecycle. There is no custom `DllMain`. Installation waits for VISE's matched target on a script tick, with bounded retries for busy threads. No runner filename or EXE base is assumed. The SDK's function-entry detour API is not used for these mid-function sites.

Support is restricted to the mapped x64 PE for build 1.0.2.1: size 184995840, COFF timestamp 6AF783D4, supplied geographical-function prologue, supported unwind recipe and all original A/B/C/D/E bytes. B's original displacement must resolve to setter RVA 00410BE0. Other runners are untested and require the same mapped image and a compatible host.

## Correctness and safety review

A reproduces MOV/AND, then changes only local BPL for already-discovered whitelisted EBX. Its displaced AND flags are preserved; the original resume path subsequently overwrites flags. B independently checks actual discovery bit 0 and explicitly whitelists ECX. It returns EAX=1 only for replay, otherwise tail-jumping to the setter with original return address, shadow space and fifth argument intact. The ECX check and A flag preservation intentionally retain the starter's deviations from v3's incidental EBX helper/flag behavior.

C/D/E only observe existing rejection, deferral and fallback paths. Locked increments support concurrent evaluation. No C++ calls, allocations or logging occur inside stubs. Registers/flags are preserved except for displaced instruction effects and intended A/B results. No discovery memory, timer logic or UI setting is modified. The game owns eligibility, construction, submission and cleanup. There is no coordinate polling or imitation overlay.

All patches have rel32 reach to an arena with RX code, RW data, and RO unwind tables. Pointers and function tables are prepared before publication. Original bytes are checked again during the transaction. The matching VISE thread-suspension implementation acquires VISE's process-specific patch mutex, repeatedly enumerates to a stable thread set and checks contexts. Installation refuses while a suspended instruction pointer is in the geographical function; the installer's stack is checked before suspension too. No logging, heap allocation, loader work or arbitrary callbacks occur while threads are suspended. This has the same user-mode limitation as VISE: an externally created thread after final enumeration is not covered. No debugger, driver or Windows security changes are involved.

The five sites form one transaction. Failed publication restores bytes and protections before threads resume. An unrecoverable OS failure during rollback terminates the process rather than resuming a partial patch. Ordinary mismatches and busy/protection failures fail closed. Installation does not rely on multi-byte writes being atomic.

Per-interval unwind recipes account for the original frame and each temporary push. Original prologue/unwind codes must match; EH handlers/chaining cause refusal. Ignored CS prefixes prevent Windows' epilogue recognizer misidentifying in-function jumps as tail calls after a dismantled frame. B's actual setter tail call retains ordinary semantics. SAVE_XMM128_FAR supplies an unscaled XMM6 save offset adjusted for transient pushes. These details were corrected using actual `RtlVirtualUnwind` tests. This does not establish compatibility with every instrumentation tool, CET configuration, external patcher or future Windows implementation.

The module is pinned before publication. Stub memory and unwind registration remain until process exit. Shutdown unregisters diagnostics without unsafe hook removal. No reinitialization or hot unload is offered.

## Build and verification

Requires CMake, MSVC x64 tools, Windows SDK and matching VISE source. The runtime is statically linked. Build used MSVC 19.50.35726 and Windows SDK 10.0.26100.0.

```powershell
git clone --depth 1 --branch v0.5.2 https://github.com/letilav0/VISE.git third_party/VISE
cmake -S . -B build -G "Visual Studio 18 2026" -A x64
cmake --build build --config RelWithDebInfo
ctest --test-dir build -C RelWithDebInfo --output-on-failure
```

Visual Studio 2022 may use its corresponding generator. `VISE_ROOT` can select an existing matching checkout. The generated header is checked in, so normal builds require no Python/GNU tools. For stub development only, `tools/generate_stubs.py` supports GNU binutils or clang/LLVM on PATH; regenerate after editing its assembly or whitelist. `build/stubs_disassembly.txt` records disassembly. Reused VISE code is licensed under [VISE-LICENSE.txt](VISE-LICENSE.txt).

The execution harness tests all 48 hashes, unmatched hashes, actual bit clear/set, replay disabled and B null-record fallback. It checks unchanged discovery memory, stack balance, argument GPRs, B's fifth argument/flags, A's BPL and defined AND flags, and C/D/E outcomes. Unwind tests recover caller RIP/RSP, saved GPRs and XMM6 at generated instruction boundaries. Synthetic image tests cover identity, EH-handler rejection, rel32 boundaries, reachable allocation, byte validation, rollback after two writes, successful publication, duplicate rejection and restored RX protection. Mock-host tests check ABI prefix negotiation, zeroed info output, delayed readiness, unsupported target, duplicate init and shutdown. Export inspection confirms unmangled VISE entry/shutdown exports in the x64 ASI.

The user has confirmed raw notification replay and reports no reproducible compatibility issues. Detailed coverage of persistence, loading/chapters, rapid crossings and deferral is not established by that report. The v2/v3 difference remains unexplained. No production-readiness claim is made.

## Setup package development

`cmake --build build --config RelWithDebInfo --target package` creates the renamed ASI and a folder/ZIP with exactly `show-me-the-logos.asi`, `Install.cmd` and `Uninstall.cmd`. `installer/Setup.ps1` is the maintained source; `tools/package.ps1` embeds it in both CMD scripts, so no separate helper file is needed. VISE's MIT notice is embedded in each script and in the standalone ASI's RCDATA resource, `VISE_NOTICE`.

Setup uses Windows PowerShell 5.1 and standard Windows/.NET APIs. Auto detection reads the standard AmericasLauncher paths, `CustomRunnersDir`, and VODKA's `paths.larpExe`; manual drag/drop and multi-install selection are fallbacks. It honors `plugins_dir` and `profiles_dir`, refuses while a VODKA process runs, and leaves an existing complete VISE install alone. Uninstall only removes the renamed ASI. Recognized legacy `DistrictNotificationReplay.asi` builds are backed up during installation so both cannot load together; unknown legacy copies cause refusal. Plugin updates are staged and atomically replaced, with rollback if legacy migration fails.

Fresh installs query GitHub's latest stable VISE release, select the Windows x64 runner bundle, stream its download with byte-based progress, check the API SHA-256 digest, and extract into a unique temporary directory with archive path/duplicate/symlink checks. The verified official installer's PowerShell payload runs in a separate process with `/install <target> --no-trainer`. An indeterminate progress indicator accompanies this step. Target paths travel via environment variables, not generated shell commands. The official installer preserves existing files according to its own rules. We do not remove VISE on uninstall because other mods share it. Existing incomplete/disabled VISE installs are refused for manual repair rather than guessed at.

The latest bundle inspected and tested for setup was VISE 0.6.0. That is an installer test, not a claim of in-game validation against 0.6.0; the plugin is still built with pinned 0.5.2 SDK source and uses the ABI 1.2 prefix. Future releases must still advertise the expected Windows x64, build 1.0.2.1 bundle schema or setup refuses them.

CTest now also runs `tests/setup_tests.ps1` with fixture folders and mocked network/process checks. It covers detection, drag/drop, configured paths, existing/fresh VISE flows, updates, preservation, uninstall, running-process refusal, migration rollback, hash/network/installer failures and unsafe archives. `tests/setup_integration.ps1 -Online` is an explicit live-network test that downloads the latest real release and runs its installer only in a temporary project/build fixture; it also exercises the generated CMD files and special-character paths. No test launches the fixture's placeholder `vodka.exe` or modifies the player's installation. Setup logs are in `build/setup-online-integration.log`.

## Repository contents

Git tracks the plugin source, generated stub header/assembly, project-owned build tools, installer source, tests, documentation, license notice and README image. Local SDK checkouts, downloaded bundles, build/release output, diagnostic logs, and the original RE/CE reference material are ignored. None of the ignored investigation material is needed to build the checked-in native implementation. A clean checkout still requires fetching the pinned VISE source using the build instructions above; it is deliberately not vendored. Runtime diagnostic counters remain enabled.
