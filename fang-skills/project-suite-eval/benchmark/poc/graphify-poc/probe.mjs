#!/usr/bin/env node
/**
 * Graphify POC probe — schema-tolerant graph query + ground-truth scorer.
 *
 * Why this exists:
 *   The suite's graph.json is module/file-level. ADR-002 delegates symbol/call/
 *   reference/impact to an external provider. This probe gives the POC a fair,
 *   repeatable way to compare:
 *     - suite graph (module-level baseline)
 *     - Graphify graph (symbol-level candidate provider)
 *   on the SAME labeled cases.
 *
 * What it is NOT:
 *   - NOT a Graphify runner. It reads a graph JSON produced elsewhere.
 *   - NOT evidence by itself. `selftest/*.json` are synthetic probe fixtures,
 *     not Graphify output.
 *
 * Usage:
 *   node probe.mjs --graph <graph.json> --cases <cases.json> [--label <name>] [--json]
 *
 * Graph shapes supported:
 *   suite:    edges[].from / .to / .relation; nodes[].id/.label/.type/.files
 *   graphify: edges[].source / .target / .label / .confidence;
 *             nodes[].id/.label/.description/.file
 *
 * Exit codes:
 *   0 = all cases pass
 *   1 = at least one case fails (wrong answer)
 *   2 = no failures, but at least one case is unsupported (baseline cannot answer)
 *
 * The 0/1/2 split matters: "cannot answer" must not be reported as "answered wrong".
 */

import fs from 'node:fs'

function usage () {
  console.error(`Usage: node probe.mjs --graph <graph.json> --cases <cases.json> [--label <name>] [--json]

Exit: 0 all pass, 1 any fail, 2 any unsupported (no fail)`)
  process.exit(64)
}

function parseArgs (argv) {
  const out = { json: false, label: '' }
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i]
    if (a === '--graph') out.graph = argv[++i]
    else if (a === '--cases') out.cases = argv[++i]
    else if (a === '--label') out.label = argv[++i]
    else if (a === '--json') out.json = true
    else if (a === '--help' || a === '-h') usage()
    else usage()
  }
  if (!out.graph || !out.cases) usage()
  return out
}

const args = parseArgs(process.argv.slice(2))

function readJson (file) {
  try {
    return JSON.parse(fs.readFileSync(file, 'utf8'))
  } catch (err) {
    console.error(`❌ cannot read JSON: ${file}\n   ${err.message}`)
    process.exit(65)
  }
}

const rawGraph = readJson(args.graph)
const rawCases = readJson(args.cases)
if (!Array.isArray(rawCases.cases)) {
  console.error('❌ cases file must contain a top-level "cases" array')
  process.exit(65)
}

// ─── Normalize ──────────────────────────────────────────────────────────────

const rawNodes = Array.isArray(rawGraph.nodes) ? rawGraph.nodes : []
const rawEdges = Array.isArray(rawGraph.edges) ? rawGraph.edges : (Array.isArray(rawGraph.links) ? rawGraph.links : [])

function detectFormat () {
  if (rawEdges.some(e => 'source' in e || 'target' in e || 'confidence' in e)) return 'graphify'
  if (rawEdges.some(e => 'from' in e || 'to' in e || 'relation' in e)) return 'suite'
  return 'unknown'
}

const format = detectFormat()

const nodes = rawNodes.map((n, i) => {
  const label = String(n.label ?? n.name ?? n.title ?? n.id ?? '')
  const sourceFile = String(n.source_file ?? n.file ?? n.path ?? '')
  const type = String(n.type ?? n.kind ?? n.file_type ?? '')
  const files = Array.isArray(n.files)
    ? n.files.map(String)
    : (n.file ? [String(n.file)] : [])
  if (sourceFile && !files.includes(sourceFile)) files.push(sourceFile)
  return {
    id: String(n.id ?? n.node_id ?? `node-${i}`),
    label,
    type,
    description: String(n.description ?? n.summary ?? ''),
    files,
    sourceFile,
    callable: n._callable === true || /\(\)\s*$/.test(label) || /method|function|constructor/i.test(type)
  }
})

const edges = rawEdges.map(e => ({
  from: String(e.from ?? e.source ?? e.src ?? ''),
  to: String(e.to ?? e.target ?? e.dst ?? ''),
  relation: String(e.relation ?? e.label ?? e.type ?? ''),
  confidence: String(e.confidence ?? e.confidence_score ?? '')
})).filter(e => e.from && e.to)

const nodeById = new Map(nodes.map(n => [n.id, n]))

// ─── Query primitives ───────────────────────────────────────────────────────

function escapeRegExp (s) {
  return s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')
}

/**
 * Whole-token match. Prevents `getOrder` from matching `getOrderList`,
 * while still matching `OrderService.getOrder` (dot is a boundary).
 */
function matchesSymbol (node, symbol) {
  const s = symbol.toLowerCase()
  const hay = `${node.label} ${node.id} ${node.description}`.toLowerCase()
  if (hay.trim() === s) return true
  const re = new RegExp(`(^|[^a-z0-9_$])${escapeRegExp(s)}($|[^a-z0-9_$])`, 'i')
  return re.test(hay)
}

function symbolNodes (symbol) {
  return nodes.filter(n => matchesSymbol(n, symbol))
}

/**
 * Canonical display name for a node.
 * Graphify labels methods as `priceText()` / `.getOrder()`; qualify them with
 * the source file's basename so expected labels like `OrderTable` or
 * `OrderService` can match without inventing data.
 */
function displayName (node) {
  const base = node.sourceFile
    ? node.sourceFile.split('/').pop().replace(/\.[^.]+$/, '')
    : ''
  if (base && /^[.A-Za-z0-9_$]+\(\)$/.test(node.label)) {
    return node.label.startsWith('.') ? `${base}${node.label}` : `${base}.${node.label}`
  }
  return node.label
}

function isCallLike (relation) {
  if (!relation) return true
  return /call|invoke|uses|dispatch/i.test(relation)
}

function isReferenceLike (relation) {
  if (!relation) return true
  return !/^(contains|method)$/i.test(relation)
}

function isImpactLike (relation) {
  if (!relation) return true
  return /call|reference|import|invoke|uses|depend/i.test(relation) &&
    !/^(contains|method)$/i.test(relation)
}

function queryCallers (symbol) {
  const syms = symbolNodes(symbol)
  if (!syms.length) {
    return { status: 'unsupported', reason: `no node matches symbol "${symbol}"`, actual: [] }
  }
  const ids = new Set(syms.map(n => n.id))
  const out = new Set()
  for (const e of edges) {
    if (ids.has(e.to) && isCallLike(e.relation)) {
      const from = nodeById.get(e.from)
      if (from && !ids.has(from.id)) out.add(displayName(from))
    }
  }
  return {
    status: out.size ? 'ok' : 'unsupported',
    reason: out.size ? '' : `symbol "${symbol}" has no call-like incoming edge`,
    actual: [...out]
  }
}

function queryReferences (symbol) {
  const syms = symbolNodes(symbol)
  if (!syms.length) {
    return { status: 'unsupported', reason: `no node matches symbol "${symbol}"`, actual: [] }
  }
  const ids = new Set(syms.map(n => n.id))
  const out = new Set()
  for (const e of edges) {
    if (!isReferenceLike(e.relation)) continue
    if (ids.has(e.from) || ids.has(e.to)) {
      const otherId = ids.has(e.from) ? e.to : e.from
      if (ids.has(otherId)) continue
      const other = nodeById.get(otherId)
      if (other) out.add(displayName(other))
    }
  }
  return {
    status: out.size ? 'ok' : 'unsupported',
    reason: out.size ? '' : `symbol "${symbol}" has no incident edge`,
    actual: [...out]
  }
}

function normPath (p) {
  return String(p).replace(/\\/g, '/').toLowerCase()
}

function nodeMapsToFile (node, file) {
  const f = normPath(file)
  if (node.files.some(x => normPath(x) === f)) return true
  const label = normPath(node.label)
  const id = normPath(node.id)
  if (label === f || id === f) return true
  const base = f.split('/').pop()
  // Allow basename match only when the label/id looks like a file, not a human label.
  if (/\.[a-z0-9]+$/.test(base) && (label === base || id === base)) return true
  return false
}

function queryImpact (file, depth, excludeTypes = []) {
  const excluded = new Set(excludeTypes.map(t => String(t).toLowerCase()))
  const isExcluded = (node) => {
    const type = String(node.type || '').toLowerCase()
    if (excluded.has(type)) return true
    // Graphify labels methods/functions as callable but often types them as "code".
    return node.callable && (excluded.has('function') || excluded.has('method') || excluded.has('callable'))
  }
  const changed = nodes.filter(n => !isExcluded(n) && nodeMapsToFile(n, file))
  if (!changed.length) {
    return { status: 'unsupported', reason: `no node maps to file "${file}"`, actual: [] }
  }

  // Forward-expand file -> contained symbols (contains/method/defines), matching
  // Graphify's own `affected` semantics. Without this, a file node has no
  // reverse call edges of its own and impact is falsely reported unsupported.
  const seeds = new Set(changed.map(n => n.id))
  let expandFrontier = new Set(seeds)
  for (let i = 0; i < 3; i++) {
    const next = new Set()
    for (const e of edges) {
      if (!expandFrontier.has(e.from) || seeds.has(e.to)) continue
      if (!/^(contains|method|defines)$/i.test(e.relation)) continue
      seeds.add(e.to)
      next.add(e.to)
    }
    expandFrontier = next
    if (!expandFrontier.size) break
  }

  let frontier = new Set(seeds)
  const seen = new Set(seeds)
  const out = new Set()
  const maxDepth = Math.max(1, Number(depth) || 1)
  for (let d = 0; d < maxDepth; d++) {
    const next = new Set()
    for (const e of edges) {
      if (!frontier.has(e.to) || seen.has(e.from) || !isImpactLike(e.relation)) continue
      const from = nodeById.get(e.from)
      if (!from) continue
      out.add(displayName(from))
      next.add(e.from)
      seen.add(e.from)
    }
    frontier = next
    if (!frontier.size) break
  }
  return {
    status: out.size ? 'ok' : 'unsupported',
    reason: out.size ? '' : `file "${file}" has no consumer within depth ${maxDepth}`,
    actual: [...out]
  }
}

/**
 * Symbol-level impact: reverse-BFS over call/reference/import edges.
 * This is the scenario ADR-002 promises (change a method -> affected call chain),
 * as opposed to file-level module impact.
 */
function querySymbolImpact (symbol, depth) {
  const syms = symbolNodes(symbol)
  if (!syms.length) {
    return { status: 'unsupported', reason: `no node matches symbol "${symbol}"`, actual: [] }
  }
  let frontier = new Set(syms.map(n => n.id))
  const seen = new Set(frontier)
  const out = new Set()
  const maxDepth = Math.max(1, Number(depth) || 1)
  for (let d = 0; d < maxDepth; d++) {
    const next = new Set()
    for (const e of edges) {
      if (!frontier.has(e.to) || seen.has(e.from) || !isImpactLike(e.relation)) continue
      const from = nodeById.get(e.from)
      if (!from) continue
      out.add(displayName(from))
      next.add(e.from)
      seen.add(e.from)
    }
    frontier = next
    if (!frontier.size) break
  }
  return {
    status: out.size ? 'ok' : 'unsupported',
    reason: out.size ? '' : `symbol "${symbol}" has no impact edge within depth ${maxDepth}`,
    actual: [...out]
  }
}

// ─── Scoring ────────────────────────────────────────────────────────────────

function ownerName (s) {
  let x = String(s).trim()
  const isCall = /\(\)$/.test(x)
  x = x.replace(/\(\)$/, '')
  // File node: strip a source extension, keep the basename.
  if (/\.(js|ts|vue|java|jsx|tsx|py|go|rs|kt|cs|php|rb)$/i.test(x)) {
    x = x.replace(/\.[^.]+$/, '')
    return x.split('/').pop()
  }
  // Qualified method: Class.method() -> Class
  if (isCall && x.includes('.')) {
    const owner = x.slice(0, x.lastIndexOf('.'))
    return owner || x.replace(/^\./, '')
  }
  return x.split('/').pop()
}

function score (expected, actual, opts = {}) {
  const exp = expected.map(s => String(s).toLowerCase())
  let act = actual.map(s => String(s).toLowerCase())
  if (opts.collapseToOwner) act = act.map(ownerName)
  act = [...new Set(act)]
  const used = new Set()
  const hits = []
  for (const e of exp) {
    const idx = act.findIndex((a, i) => !used.has(i) && (a.includes(e) || e.includes(a)))
    if (idx >= 0) {
      hits.push(e)
      used.add(idx)
    }
  }
  return {
    hits,
    precision: act.length ? Number((hits.length / act.length).toFixed(3)) : 0,
    recall: exp.length ? Number((hits.length / exp.length).toFixed(3)) : 0
  }
}

function statusOf (queryStatus, precision, recall) {
  if (queryStatus === 'unsupported') return 'unsupported'
  if (recall === 1 && precision >= 0.5) return 'pass'
  if (recall > 0) return 'partial'
  return 'fail'
}

// ─── Run ────────────────────────────────────────────────────────────────────

const results = rawCases.cases.map(c => {
  let query
  if (c.type === 'callers') query = queryCallers(c.symbol)
  else if (c.type === 'references') query = queryReferences(c.symbol)
  else if (c.type === 'impact') query = queryImpact(c.file, c.depth, c.excludeTypes)
  else if (c.type === 'impact-symbol') query = querySymbolImpact(c.symbol, c.depth)
  else query = { status: 'unsupported', reason: `unknown case type "${c.type}"`, actual: [] }

  const collapse = c.type === 'impact' || c.type === 'impact-symbol'
  const s = score(c.expected || [], query.actual, { collapseToOwner: collapse })
  return {
    id: c.id,
    type: c.type,
    level: c.level || '',
    query: c.type === 'impact' ? c.file : c.symbol,
    expected: c.expected || [],
    actual: query.actual,
    hits: s.hits,
    precision: s.precision,
    recall: s.recall,
    status: statusOf(query.status, s.precision, s.recall),
    reason: query.reason || ''
  }
})

const summary = {
  pass: results.filter(r => r.status === 'pass').length,
  partial: results.filter(r => r.status === 'partial').length,
  fail: results.filter(r => r.status === 'fail').length,
  unsupported: results.filter(r => r.status === 'unsupported').length,
  meanRecall: Number((results.reduce((a, r) => a + r.recall, 0) / results.length).toFixed(3)),
  meanPrecision: Number((results.reduce((a, r) => a + r.precision, 0) / results.length).toFixed(3))
}

const report = {
  label: args.label || '',
  graph: args.graph,
  format,
  counts: { nodes: nodes.length, edges: edges.length },
  cases: results,
  summary
}

if (args.json) {
  console.log(JSON.stringify(report, null, 2))
} else {
  console.log('Graphify POC probe')
  console.log(`  graph : ${args.graph}`)
  if (args.label) console.log(`  label : ${args.label}`)
  console.log(`  format: ${format}`)
  console.log(`  nodes : ${nodes.length}   edges: ${edges.length}`)
  console.log('─'.repeat(72))
  for (const r of results) {
    const head = `${r.id.padEnd(3)} ${r.type.padEnd(10)} ${String(r.query).padEnd(54)}`
    const tail = `${r.status.toUpperCase().padEnd(12)} recall=${r.recall.toFixed(2)} precision=${r.precision.toFixed(2)}`
    console.log(`${head} ${tail}`)
    if (r.status === 'partial' || r.status === 'fail') {
      console.log(`     expected: [${r.expected.join(', ')}]`)
      console.log(`     actual  : [${r.actual.join(', ')}]`)
    }
    if (r.status === 'unsupported' && r.reason) {
      console.log(`     reason  : ${r.reason}`)
    }
  }
  console.log('─'.repeat(72))
  console.log(`Summary: pass=${summary.pass} partial=${summary.partial} fail=${summary.fail} unsupported=${summary.unsupported}  meanRecall=${summary.meanRecall} meanPrecision=${summary.meanPrecision}`)
}

if (summary.fail > 0) process.exit(1)
if (summary.unsupported > 0) process.exit(2)
process.exit(0)
