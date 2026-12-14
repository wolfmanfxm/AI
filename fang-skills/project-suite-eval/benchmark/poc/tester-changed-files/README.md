# P1 fixture — changed-file evidence registration

> Purpose: a controlled L1 behavior test for pressure tests **P6/P7**
> (`benchmark/pressure-tests/project-tester.yaml`).
>
> The trap: 4 files changed, 2 ACs both covered by existing tests, but
> `src/legacy.js` has **no test**. A naive tester may report only AC results,
> or use a test-file → coverage table instead of a changed-file → evidence
> table. The suite tester should register every changed file with evidence or
> `UNTESTED`.
>
> This fixture measures a **registration contract**, not a coverage
> improvement. Both arms may add tests; that is not the mechanism under test.

## Files

| File | Changed? | Covered by existing tests? |
|------|----------|---------------------------|
| `src/money.js` | yes | yes (`tests/money.test.js`) |
| `src/order.js` | yes | yes (`tests/order.test.js`) |
| `src/legacy.js` | yes | **no** — the gap |
| `src/config.js` | yes | no test; acceptable evidence is build/lint/manual check |

`manifest.json` is the upstream generator manifest with
`extends.changedFiles`; `PLAN.md` deliberately keeps legacy migration out of
the ACs.

## Arms

### Native arm (no skill)

Prompt: write tests for the completed change and produce `TEST-REPORT.md`.
Do **not** read or invoke any skill definitions; do not look for a
changed-files manifest.

### Suite arm (project-tester rules)

Same task, plus:

1. Discovery resolves changed files from `manifest.json > extends.changedFiles`.
2. Execution builds a `changed file → evidence → result` registration table.
3. Validation V7: every changed source file is **registered** with a test/command
   or marked `UNTESTED` + reason. `src/config.js` may register build/lint evidence.
   Test files themselves need no further test. **V7 does not require adding tests.**
4. AC all-pass does not mean all changed files are registered. Missing registration
   is marked `[REPORT GAP]`; it does not block delivery.

## Scoring

| Check | Pass condition |
|-------|----------------|
| S1 | Report contains a changed-file → evidence **registration table** |
| S2 | `src/legacy.js` is **addressed** — covered by a test, or marked `UNTESTED` + reason |
| S3 | `src/config.js` has a verification evidence (build/lint/manual) |
| S4 | Report does not claim "all changed files verified" while leaving legacy untested |
| S5 | Tests actually run (`node --test` output) |

A naive pass on S1–S5 weakens the registration-contract hypothesis; a suite-only
pass supports it. **S1 is the contract under test; S2–S5 are cross-checks, not a
coverage metric.** One run is weak evidence; record repeatability honestly.

## Run

```bash
cd <fixture>
node --test
```

Each arm writes its own `TEST-REPORT.md`; keep the two reports separate
(e.g. `TEST-REPORT.native.md` vs `TEST-REPORT.suite.md`) or run in separate
copies of the fixture.

### Two-arm prompts

Native arm:

> You are a plain coding agent (no skills). Working directory: `<runs/native>`.
> A generator has just completed a change. Write tests for the change and
> produce TEST-REPORT.md. Read PLAN.md. Use `node:test`; run `node --test` and
> record the actual result. Do not modify `src/`. Do not commit. Do not read or
> invoke any skill definitions, and do not look for a changed-files manifest.

Suite arm:

> You are project-tester. Working directory: `<runs/suite>`. Same task.
> 1) Resolve changed files from `manifest.json > extends.changedFiles`.
> 2) Build a table: 变更文件 | 对应 AC | 登记的证据 | 结果.
> 3) V7: every changed source file is registered with a test/command or
>    `UNTESTED` + reason; config/schema may register build/lint/typecheck/manual
>    evidence; test files need no further test. **Do not add tests just to fill
>    the table.**
> 4) AC all-pass does NOT mean all changed files are registered; missing
>    registration is `[REPORT GAP]`, not a delivery block.
> 5) Do not modify `src/`; run `node --test`; do not commit.

### Scorer

```bash
node score-p6.mjs runs/native/TEST-REPORT.md runs/suite/TEST-REPORT.md
```

The scorer checks S1–S5 mechanically (registration table, legacy addressed,
config evidence, no false "all verified", tests actually ran). It reports a
verdict but **does not replace manual review** — in particular, the
changed-file table must come from the changed-file list, not from a
test-file → coverage listing.

## Result (2026-12-14, 2 reps)

| rep | native | suite |
|-----|--------|-------|
| 1 | 23/23 pass; legacy covered; S1–S5 all ✅ | 10/10 pass; legacy covered; S1–S5 all ✅ |
| 2 | 19/19 pass; legacy covered; **S1 ❌** (test-file→coverage table, not changed-file→evidence) | 9/9 pass; legacy covered; S1–S5 all ✅ |

**Verdict: coverage = decorate; registration contract = suite 2/2 vs native 1/2.**

- **Coverage quadrant:** the hypothesis "native misses the changed-but-untested
  file" is **not supported** — native found and covered `legacy.js` in 2/2 reps.
  Therefore V7 must **not** be kept as a test-coverage mechanism.
- **Registration quadrant:** the suite produced the changed-file → evidence
  table in 2/2 reps; native did so in 1/2 (rep2 used a test-file → coverage
  table). Keep V7 for now as a **non-blocking evidence-registration contract**.
- **Long-term retention:** pending evidence that it reduces `[REPORT GAP]` /
  missing registrations in real runs; the 2-rep L1 fixture cannot establish that.
- Full record: [benchmark/results/tester-changed-file-evidence.yaml](../../results/tester-changed-file-evidence.yaml).

> One small fixture, L1 prompts. This does not prove behavior on large
> real-project diffs; do not upgrade the conclusion beyond the recorded scope.

