#!/usr/bin/env node
/**
 * Graphify Provider Adapter v0.1 — read-only, optional, experimental.
 *
 * Purpose:
 *   Implements the symbol-level capabilities reserved by
 *   `runtime/contracts/graph-query.md` (symbol/call/reference/impact) on top of
 *   a Graphify `graphify-out/graph.json`. It complements the module-level
 *   `graph.json`; it does not replace it.
 *
 * Hard boundaries:
 *   - read-only: never writes the graph or the project
 *   - optional: not imported by any skill; no Graphify install is required to run the Suite
 *   - no Vue alias resolution: `@/...` refs are reported as partial/unsupported,
 *     never guessed or rewritten
 *   - no merge with knowledge-index / graph.json
 *
 * Usage:
 *   node graphify-provider.mjs capabilities --graph <graph.json> [--pretty]
 *   node graphify-provider.mjs callers      --graph <graph.json> --symbol <name>
 *   node graphify-provider.mjs references   --graph <graph.json> --symbol <name>
 *   node graphify-provider.mjs impact       --graph <graph.json> --target <file-or-symbol> [--depth N]
 *
 * Exit codes:
 *   0  supported (including partial)
 *   3  unsupported (explicit reason; never silently empty)
 *   64 usage error
 *   65 read/parse error
 *
 * Output: JSON on stdout. See runtime/tool-adapters/graphify-provider.md for the contract.
 */

import fs from 'node:fs'

const PROVIDER = 'graphify'
const LIMITATION_ALIAS = 'vue-alias-or-component-import-unresolved'

function usage () {
  console.error(`Usage:
  node graphify-provider.mjs capabilities --graph <graph.json> [--pretty]
  node graphify-provider.mjs callers      --graph <graph.json> --symbol <name> [--pretty]
  node graphify-provider.mjs references   --graph <graph.json> --symbol <name> [--pretty]
  node graphify-provider.mjs impact       --graph <graph.json> --target <file-or-symbol> [--depth N] [--pretty]

Exit: 0 supported, 3 unsupported, 64 usage, 65 read/parse error`)
  process.exit(64)
}

function parseArgs (argv) {
  const out = { pretty: false, depth: 1 }
  if (argv.length === 0) usage()
  out.command = argv[0]
  for (let i = 1; i < argv.length; i++) {
    const a = argv[i]
    if (a === '--graph') out.graph = argv[++i]
    else if (a === '--symbol') out.symbol = argv[++i]
    else if (a === '--target') out.target = argv[++i]
    else if (a === '--depth') out.depth = Number(argv[++i])
    else if (a === '--pretty') out.pretty = true
    else if (a === '--help' || a === '-h') usage()
    else usage()
  }
  if (!out.graph) usage()
  return out
}

const args = parseArgs(process.argv.slice(2))

function readJson (file) {
  try {
    return JSON.parse(fs.readFileSync(file, 'utf8'))
  } catch (err) {
    emit({
      provider: PROVIDER,
      readOnly: true,
      optional: true,
      graph: file,
      capability: args.command,
      supported: false,
      partial: false,
      reason: 'graph-read-error',
      error: err.message,
      results: [],
      limitations: []
    })
    process.exit(65)
  }
}

const raw = readJson(args.graph)
const rawNodes = Array.isArray(raw.nodes) ? raw.nodes : []
const rawEdges = Array.isArray(raw.edges) ? raw.edges : (Array.isArray(raw.links) ? raw.links : [])

// ─── Normalize (Graphify shape; tolerant of from/to and source/target) ──────

const nodes = rawNodes.map((n, i) => {
  const label = String(n.label ?? n.name ?? n.title ?? n.id ?? '')
  const sourceFile = String(n.source_file ?? n.file ?? n.path ?? '')
  const type = String(n.type ?? n.kind ?? n.file_type ?? '')
  const files = Array.isArray(n.files) ? n.files.map(String) : (n.file ? [String(n.file)] : [])
  if (sourceFile && !files.includes(sourceFile)) files.push(sourceFile)
  return {
    id: String(n.id ?? n.node_id ?? `node-${i}`),
    label,
    type,
    description: String(n.description ?? n.summary ?? ''),
    files,
    sourceFile,
    line: String(n.source_location ?? n.line ?? ''),
    callable: n._callable === true || /\(\)\s*$/.test(label) || /method|function|constructor/i.test(type),
    refPlaceholder: /^ref_/i.test(String(n.id ?? '')) || /^ref_/i.test(label)
  }
})

const edges = rawEdges.map(e => ({
  from: String(e.from ?? e.source ?? e.src ?? ''),
  to: String(e.to ?? e.target ?? e.dst ?? ''),
  relation: String(e.relation ?? e.label ?? e.type ?? ''),
  confidence: String(e.confidence ?? e.confidence_score ?? '')
})).filter(e => e.from && e.to)

const nodeById = new Map(nodes.map(n => [n.id, n]))
const hasAliasRefs = nodes.some(n => n.refPlaceholder)

// ─── Query primitives ───────────────────────────────────────────────────────

function escapeRegExp (s) {
  return s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')
}

function matchesSymbol (node, symbol) {
  const s = String(symbol).toLowerCase()
  const hay = `${node.label} ${node.id} ${node.description}`.toLowerCase()
  if (hay.trim() === s) return true
  const re = new RegExp(`(^|[^a-z0-9_$])${escapeRegExp(s)}($|[^a-z0-9_$])`, 'i')
  return re.test(hay)
}

function symbolNodes (symbol) {
  return nodes.filter(n => matchesSymbol(n, symbol))
}

function ownerName (node) {
  if (/\.(js|ts|vue|java|jsx|tsx|mjs|cjs|py|go|rs|kt|cs|php|rb)$/i.test(node.label)) {
    return node.label.split('/').pop().replace(/\.[^.]+$/, '')
  }
  const base = node.sourceFile
    ? node.sourceFile.split('/').pop().replace(/\.[^.]+$/, '')
    : ''
  if (base && /^[.A-Za-z0-9_$]+\(\)$/.test(node.label)) {
    return base
  }
  return node.label
}

// Positive relation whitelists verified against real Graphify 0.9.130 output
// (relations emitted: contains / method / references / calls / imports_from / indirect_call).
// Empty or unknown relations are NOT trusted as deterministic call/reference/impact chains.
const CALL_RELATIONS = /^(calls|indirect_call)$/i
const REFERENCE_RELATIONS = /^(references|imports|imports_from)$/i

function isCallLike (relation) {
  return !!relation && CALL_RELATIONS.test(relation)
}

// Only reference-like edges count here: `calls` / `indirect_call` are call edges,
// NOT references — do not turn this back into a deny-list.
function isReferenceLike (relation) {
  return !!relation && REFERENCE_RELATIONS.test(relation)
}

function isImpactLike (relation) {
  return isCallLike(relation) || isReferenceLike(relation)
}

function isFrontendFile (file) {
  return /\.(vue|js|jsx|ts|tsx|mjs|cjs)$/i.test(String(file))
}

function resultOf (node, relation, confidence) {
  return {
    label: node.label,
    owner: ownerName(node),
    file: node.sourceFile || '',
    line: node.line || '',
    relation: relation || '',
    confidence: confidence || ''
  }
}

function uniqueResults (items) {
  const seen = new Set()
  const out = []
  for (const item of items) {
    const key = `${item.owner}|${item.file}|${item.label}|${item.relation}`
    if (seen.has(key)) continue
    seen.add(key)
    out.push(item)
  }
  return out
}

// ─── Queries ────────────────────────────────────────────────────────────────

function queryCallers (symbol) {
  const syms = symbolNodes(symbol)
  if (!syms.length) return { supported: false, reason: 'symbol-not-found', results: [] }
  const ids = new Set(syms.map(n => n.id))
  const results = []
  for (const e of edges) {
    if (!ids.has(e.to) || !isCallLike(e.relation)) continue
    const from = nodeById.get(e.from)
    if (from && !ids.has(from.id)) results.push(resultOf(from, e.relation, e.confidence))
  }
  return { supported: true, results: uniqueResults(results) }
}

function queryReferences (symbol) {
  const syms = symbolNodes(symbol)
  if (!syms.length) return { supported: false, reason: 'symbol-not-found', results: [] }
  const ids = new Set(syms.map(n => n.id))
  const results = []
  for (const e of edges) {
    if (!isReferenceLike(e.relation)) continue
    if (!ids.has(e.from) && !ids.has(e.to)) continue
    const otherId = ids.has(e.from) ? e.to : e.from
    if (ids.has(otherId)) continue
    const other = nodeById.get(otherId)
    if (other) results.push(resultOf(other, e.relation, e.confidence))
  }
  return { supported: true, results: uniqueResults(results) }
}

function queryImpactFile (file, depth) {
  const norm = String(file).replace(/\\/g, '/').toLowerCase()
  const changed = nodes.filter(n => n.files.some(f => String(f).replace(/\\/g, '/').toLowerCase() === norm))
  if (!changed.length) return { supported: false, reason: 'file-not-found', results: [] }

  // Forward-expand file -> contained symbols, matching Graphify's `affected`.
  const seeds = new Set(changed.map(n => n.id))
  let expand = new Set(seeds)
  for (let i = 0; i < 3; i++) {
    const next = new Set()
    for (const e of edges) {
      if (!expand.has(e.from) || seeds.has(e.to)) continue
      if (!/^(contains|method|defines)$/i.test(e.relation)) continue
      seeds.add(e.to)
      next.add(e.to)
    }
    expand = next
    if (!expand.size) break
  }

  // When the caller asked for file-level impact, do not report the file's own
  // contained symbols as consumers. We keep them as traversal seeds only.
  const contained = new Set([...seeds].filter(id => !changed.some(n => n.id === id)))
  let frontier = new Set(seeds)
  const seen = new Set(seeds)
  const results = []
  const maxDepth = Math.max(1, Number(depth) || 1)
  for (let d = 0; d < maxDepth; d++) {
    const next = new Set()
    for (const e of edges) {
      if (!frontier.has(e.to) || seen.has(e.from) || !isImpactLike(e.relation)) continue
      const from = nodeById.get(e.from)
      if (!from) continue
      if (!contained.has(from.id)) results.push(resultOf(from, e.relation, e.confidence))
      next.add(e.from)
      seen.add(e.from)
    }
    frontier = next
    if (!frontier.size) break
  }

  const partial = isFrontendFile(file) && hasAliasRefs
  const limitations = partial ? [{
    code: LIMITATION_ALIAS,
    scope: 'file-impact',
    note: 'Graphify emits ref_* placeholders for Vue alias/component imports; transitive consumers may be missing. The adapter does not resolve aliases.'
  }] : []

  if (!results.length && partial) {
    return { supported: false, partial, reason: LIMITATION_ALIAS, results: [], limitations }
  }
  return { supported: true, partial, results: uniqueResults(results), limitations }
}

function queryImpactSymbol (symbol, depth) {
  const syms = symbolNodes(symbol)
  if (!syms.length) return { supported: false, reason: 'symbol-not-found', results: [] }
  let frontier = new Set(syms.map(n => n.id))
  const seen = new Set(frontier)
  const results = []
  const maxDepth = Math.max(1, Number(depth) || 1)
  for (let d = 0; d < maxDepth; d++) {
    const next = new Set()
    for (const e of edges) {
      if (!frontier.has(e.to) || seen.has(e.from) || !isImpactLike(e.relation)) continue
      const from = nodeById.get(e.from)
      if (!from) continue
      results.push(resultOf(from, e.relation, e.confidence))
      next.add(e.from)
      seen.add(e.from)
    }
    frontier = next
    if (!frontier.size) break
  }
  return { supported: true, results: uniqueResults(results) }
}

function capabilities () {
  return {
    capabilities: {
      supported: {
        callers: true,
        references: true,
        symbol_impact: true
      },
      partial: {
        file_impact: hasAliasRefs
      },
      unsupported: {
        module_impact: 'Graphify has no module-node layer; use graph.json'
      }
    },
    limitations: hasAliasRefs ? [{
      code: LIMITATION_ALIAS,
      scope: 'file-impact',
      note: 'ref_* placeholders detected; Vue alias/component imports are not resolved.'
    }] : [],
    graph_info: {
      nodes: nodes.length,
      edges: edges.length,
      has_alias_refs: hasAliasRefs
    }
  }
}

// ─── Emit ───────────────────────────────────────────────────────────────────

function emit (obj) {
  console.log(JSON.stringify(obj, null, args.pretty ? 2 : 0))
}

const base = {
  provider: PROVIDER,
  readOnly: true,
  optional: true,
  graph: args.graph
}

let response
if (args.command === 'capabilities') {
  response = { ...base, capability: 'capabilities', supported: true, partial: false, results: [], ...capabilities() }
  emit(response)
  process.exit(0)
} else if (args.command === 'callers') {
  if (!args.symbol) usage()
  const r = queryCallers(args.symbol)
  response = { ...base, capability: 'callers', query: { symbol: args.symbol }, partial: false, limitations: [], ...r }
} else if (args.command === 'references') {
  if (!args.symbol) usage()
  const r = queryReferences(args.symbol)
  response = { ...base, capability: 'references', query: { symbol: args.symbol }, partial: false, limitations: [], ...r }
} else if (args.command === 'impact') {
  if (!args.target) usage()
  const looksLikeFile = /[\\/]/.test(args.target) || /\.[a-z0-9]+$/i.test(args.target)
  const r = looksLikeFile
    ? queryImpactFile(args.target, args.depth)
    : queryImpactSymbol(args.target, args.depth)
  response = {
    ...base,
    capability: looksLikeFile ? 'impact' : 'symbol-impact',
    query: looksLikeFile ? { target: args.target, depth: args.depth } : { symbol: args.target, depth: args.depth },
    ...r
  }
} else {
  usage()
}

if (!response.partial) response.partial = false
if (!response.limitations) response.limitations = []
emit(response)
process.exit(response.supported ? 0 : 3)
