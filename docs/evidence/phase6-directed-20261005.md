# Directed fetched Fence execution on 2026-10-05

The first directed legal-host Fence search is incomplete. The unchanged pinned
runner exited16 after510 seconds because Bitwuzla closed its protocol stream:
`Unexpected EOF response from solver` at global step128. SBY recorded ERROR,
no solver status and no traces. This is not a timeout, counterexample, proof,
or evidence that the cover is unreachable. Subsequent read-only kernel journal
inspection establishes that the test VM killed Bitwuzla for lack of memory.

The immutable bundle was exported from implementation checkpoint `6d1beeb`.
the executed source checkout was `0fbb29d`. It contains the production-identical
fetched 1x1/K2/host1024/ring4/q2 device, one cover,12 explicit legal-host/reset
assumptions,256 global steps /128 DUT clocks and timeout600. Production safety,
write reachability and eventual completion are not claimed.

## Measured resource limits

Preparation took127 seconds. Solver checks cost approximately2.8 seconds per
global step early, increasing to approximately3.1 between steps84 and104.
Controller review predicts the first concrete Fence retirement around106
post-reset DUT edges /global212–214: configuration and publication. 32
three-edge descriptor byte transactions. Then packet admission, FIFO pop,
capture, reservation, termination and retirement. This is a source-derived
expected path, not an observed witness. Extrapolated search alone exceeded
the unchanged600-second budget even before trace export. The
[dependency negative](phase6-dependency-20261005.md) separately measured134
seconds of trace/finalization after its much shorter search. Trace export
cannot be presumed free or constant for this longer, different design.

An unchanged retry or timeout extension would not resolve the solver EOF
cause. The next encoding refinement therefore drives only this concrete
profile's12 external host inputs continuously from the same legal-host
equations, initialized state and actual config/publication/request/response
handshakes. All observed-edge input values, clock/reset timing,12 selected
assumptions, stable cover label,256-step bound, timeout600 and production RTL
are unchanged. The original three symbolic pilot bundles remain separate.
Direct drives expose constants to preprocessing instead of asking the solver
to reconstruct equality-constrained symbolic pins. Removal of between-edge
variation does not alter this all-rising-edge synchronous fixed profile.
No internal DUT progress is constrained. This is an encoding refinement, not
a relaxation of the directed profile or an extension of the proof horizon.

## Fresh direct-host execution

Checkpoint `6bcf0b2` passed strict native checking with warning73 and59/59
targeted formal/exporter tests. Fresh exports of all three original symbolic
FluxTile bundles remain byte-identical. Production canonical IR and property
manifest match the first directed attempt. The task differs only in its
rebound source-set digest. All labels, selected assumptions, timing, bound
and tool selection remain unchanged.

The fresh pinned run also ended with solver EOF, runner exit16 /SBY ERROR,
after493 seconds. Its last logged reachability check is global step127. No
solver status or trace was produced. Preparation took approximately121
seconds versus127 earlier. The search still costs several seconds per global
step and has not established useful reachability or a substantial speedup.
The same near128-step failure recurred before the source-derived expected
Fence depth. This is evidence of a repeated execution problem, not a proven
solver bug or unreachable hardware path. Both attempts remain immutable.
Do not rerun either unchanged or manufacture result/receipt files.

A read-only resource snapshot at global118 /12:07:28 UTC showed
`memory.current=3662954496` bytes and `memory.peak=3687362560` bytes in the
exact locked runtime container. Its cgroup limit was `max`. All sampled
memory-event counters, including `oom` and `oom_kill`, were zero. The daemon
reported two CPUs and4094447616 bytes total memory. No per-container CPU or
memory cap was configured. These pre-failure measurements alone did not
establish the cause. The later scoped kernel journal queries do. At11:54:07 UTC
the kernel recorded `global_oom`, `CONSTRAINT_NONE` and a kill of Bitwuzla
PID66734 with2659504kB anonymous RSS in container
`7bbb8b58911b847a2a7957acf94305c163ca0ffdf765f86d811b189bbc635e94`.
The first run's retained SBY XML has hostname `7bbb8b58911b`. Its solver EOF
occurred at the same second. At12:07:58 UTC the kernel recorded the same global
OOM condition and killed PID67304 with2629896kB anonymous RSS in the exact
previously inspected R2 container
`0610c0fc1cf031582fb9905e65d4ba8df10c6d9f2548164bb93a001632c21abd`.
Thus both terminations are correlated VM kernel OOM kills, not evidence of a
solver bug or unreachable cover. A zero cgroup event count sampled earlier
does not contradict a later global VM OOM. No VM, resource limit or tool
setting was changed. Host physical RAM is24GiB. Increasing only the4GiB test
VM allocation to8GiB requires user approval and does not resolve the separate
600-second search/export budget by itself.

The retained journal logs were obtained without sudo or configuration changes:

```sh
colima --profile lunachip-phase3 ssh -- journalctl -k --utc --no-pager --since '2026-10-05 11:53:00 UTC' --until '2026-10-05 11:55:59 UTC' --grep '(?i)(oom|out of memory|kill).*(bitwuzla|qemu-x86_64)|(bitwuzla|qemu-x86_64).*(oom|out of memory|kill)'
colima --profile lunachip-phase3 ssh -- journalctl -k --utc --no-pager --since '2026-10-05 12:07:00 UTC' --until '2026-10-05 12:09:59 UTC' --grep '(?i)(oom|out of memory|kill).*(bitwuzla|qemu-x86_64)|(bitwuzla|qemu-x86_64).*(oom|out of memory|kill)'
```

## Retention

The exact input, complete output and outer log are retained outside Git at
`/Users/kq/Workspace/lunachip/.phase6-directed-evidence-20261005` as `directed`,
`directed-output` and `directed-run.log`. Output copies compare byte-identically
to the original root
`/private/tmp/lunachip-phase6-dependency-20261005.Cc5eiH`.
No typed result or receipt is manufactured for incomplete execution.
The fresh `directed-r2`, `directed-r2-output` and `directed-r2-run.log` are
also retained there. Complete output copies compare byte-identically.

| Artifact | SHA-256 |
|---|---|
| `directed/source-set.lcfs` | `5a423ddedf3dcbc8803c958977940a4b477ad0c86921ff317c5404274e12a52a` |
| `directed-run.log` | `6752f0e71a81a0def3bbec3e0bfd17a882a0ca7b2bd316bec4dbf470794634ae` |
| `directed-output/...-work/status` | `99591af9325a4d7c62edfd4b188784b35939b61a7f748ab36ecb6fba1c8a4777` |
| `directed-output/...-work/model/design_smt2.smt2` | `80dca0c378c9e0f836cd86c5796448a17f38b715cf7d0ed5674c3c6063f988b3` |
| `directed-r2/source-set.lcfs` | `ec26414009b3656d65d91fdaa5529bf3b80ffdfcbdc048f30ad99ed1a317f732` |
| `directed-r2-run.log` | `9ea168aecdc4979b5189f1b508a21b20605bba6ba01628e1f72647559634fffb` |
| `directed-kernel-oom.log` | `67375c6e988566059c63c8eea6932bda5a824f7ff3e1156ea980fa04fd8a71bc` |
| `directed-r2-kernel-oom.log` | `1aa4da1e704a4e210973591ffcaff73b266283e550dfbe80661b220922c08ef4` |
