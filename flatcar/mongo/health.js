// Container health check for ol-mongo, run by mongosh every few seconds.
// Healthy = writable primary of the replica set with FCV matching the binary.
const fs = require('fs')

// Create this file (on the host: /etc/overleaf/mongo/hold-fcv) to stop the
// automatic FCV bump, e.g. while downgrading. See UPGRADES.md.
const HOLD_FILE = '/etc/overleaf-mongo/hold-fcv'

const hello = db.hello()
if (!hello.setName) {
  // Throws (= unhealthy, retried) while an existing replica set is loading
  rs.initiate({ _id: 'overleaf', members: [{ _id: 0, host: 'ol-mongo:27017' }] })
  quit(1)
}
if (!hello.isWritablePrimary) quit(1)

const target = db.version().split('.').slice(0, 2).join('.')
const current = db.adminCommand({
  getParameter: 1,
  featureCompatibilityVersion: 1,
}).featureCompatibilityVersion.version

if (current !== target && !fs.existsSync(HOLD_FILE)) {
  db.adminCommand({ setFeatureCompatibilityVersion: target, confirm: true })
}
quit(0)
