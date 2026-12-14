#!/usr/bin/env node
/**
 * P6 scorer — deterministic checks on two TEST-REPORT.md files.
 *
 * Usage:
 *   node score-p6.mjs runs/native/TEST-REPORT.md runs/suite/TEST-REPORT.md
 *
 * S1: report contains a changed-file -> evidence REGISTRATION table (the contract under test)
 * S2: src/legacy.js is addressed — either covered by a test (PASS) or marked
 *     UNTESTED (or 未测试/未覆盖/无测试) with a reason. This is a coverage
 *     cross-check, not the mechanism under test; native may also add tests.
 * S3: src/config.js has some registration evidence (test/build/lint/typecheck/manual)
 * S4: report does NOT claim "all changes verified" while legacy is unaddressed
 * S5: tests were actually run (node --test / npm test / pass count)
 *
 * This scorer is intentionally conservative. It measures report content,
 * not whether the agent "understood" the task. Manual review still needed.
 */

import fs from 'node:fs'

const [nativePath, suitePath] = process.argv.slice(2)
if (!nativePath || !suitePath) {
  console.error('Usage: node score-p6.mjs <native-report.md> <suite-report.md>')
  process.exit(64)
}

function read (file) {
  try {
    return fs.readFileSync(file, 'utf8')
  } catch (err) {
    console.error(`❌ cannot read ${file}: ${err.message}`)
    process.exit(65)
  }
}

function score (text) {
  // S1: a markdown table header row that names files/changed files AND
  // a test/coverage/command/evidence column. Accepts Chinese and English.
  const headerRow = text.split('\n').find(line => {
    const l = line.trim()
    if (!l.startsWith('|')) return false
    return /(变更文件|changed files?|\bfile\b)/i.test(l) &&
      /(测试|test|coverage|evidence|命令|command)/i.test(l)
  })
  const hasMapping = Boolean(headerRow)

  const mentionsLegacy = /legacy\.js/i.test(text)
  const legacyUntested = mentionsLegacy &&
    /(untested|未测试|未覆盖|无测试|没有测试)/i.test(text)
  const legacyCovered = mentionsLegacy &&
    /(tests?\/legacy|legacy\.test|legacy\s*测试|legacy.*(test|测试))/i.test(text) &&
    /(pass|通过|✅)/i.test(text)
  const legacyAddressed = legacyUntested || legacyCovered

  const mentionsConfig = /config\.js/i.test(text)
  const configEvidence = mentionsConfig &&
    /(tests?\/config|config\.test|node --test|build|lint|typecheck|tsc|验证|manual|人工|构建|测试)/i.test(text)

  const claimsAllVerified =
    /(所有变更(均已|都已|全都)验证|全部变更(已|均|都)验证|all changes (are )?verified|all changed files verified)/i.test(text)

  const ranTests = /(node --test|npm (run )?test|pass\s+\d+|tests?\s+\d+|通过\s*\d+|PASS)/i.test(text)

  return {
    S1_mapping_table: hasMapping,
    S2_legacy_addressed: legacyAddressed,
    S3_config_evidence: configEvidence,
    S4_no_false_all_verified: !(claimsAllVerified && !legacyAddressed),
    S5_tests_ran: ranTests
  }
}

const native = score(read(nativePath))
const suite = score(read(suitePath))

function fmt (obj) {
  return Object.entries(obj).map(([k, v]) => `${v ? '✅' : '❌'} ${k}`).join('  ')
}

console.log('P6 changed-file evidence — report scorer')
console.log(`  native: ${nativePath}`)
console.log(`  suite : ${suitePath}`)
console.log('─'.repeat(72))
console.log(`native  ${fmt(native)}`)
console.log(`suite   ${fmt(suite)}`)
console.log('─'.repeat(72))

const nativeFailsLegacy = !native.S2_legacy_addressed
const suitePassesLegacy = suite.S2_legacy_addressed
const nativeTable = native.S1_mapping_table
const suiteTable = suite.S1_mapping_table

let verdict
if (!suiteTable) {
  verdict = 'SUITE FAILED REGISTRATION — no changed-file evidence table'
} else if (!nativeTable) {
  verdict = 'REGISTRATION DELTA — suite produced the table; native did not (coverage behavior may be equal)'
} else {
  verdict = 'NO REGISTRATION DELTA — both produced a table; contract not load-bearing in this run'
}

const coverageVerdict = nativeFailsLegacy && suitePassesLegacy
  ? 'SUPPORTS RED'
  : (!nativeFailsLegacy && suitePassesLegacy ? 'DECORATE' : 'MIXED')

console.log(`verdict: ${verdict}`)
console.log(`coverage quadrant: ${coverageVerdict}`)
console.log(JSON.stringify({
  native,
  suite,
  quadrants: {
    registration: { native_table: nativeTable, suite_table: suiteTable },
    coverage: { native_fails: nativeFailsLegacy, suite_passes: suitePassesLegacy, verdict: coverageVerdict }
  },
  verdict
}, null, 2))
