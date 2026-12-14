// Graphify POC fixture — minimal axios stub so `@/axios` imports resolve.
// This is a fixture, not the suite's production transport layer.
export function request(config) {
  return Promise.resolve({ rows: [], config })
}

export default { request }
