// Use the features that patches/ adds, in a real browser.
// Usage: node features.mjs <site url>
import assert from 'node:assert/strict'
import { randomBytes } from 'node:crypto'
import { chromium } from 'playwright-core'

const site = process.argv[2]
const email = 'test@example.com'
const password = randomBytes(18).toString('base64url')

const browser = await chromium.launch({
  executablePath: process.env.CHROME_PATH || '/usr/bin/google-chrome',
  args: ['--no-proxy-server'],
})
const page = await browser.newPage({
  viewport: { width: 1500, height: 900 },
})
page.setDefaultTimeout(20_000)
let failed = false

async function step(name, run) {
  if (failed) return
  try {
    console.log(`ok   ${name}`, (await run()) ?? '')
  } catch (error) {
    failed = true
    console.log(`FAIL ${name}\n     ${error.message.split('\n').slice(0, 6).join('\n     ')}`)
  }
}

// Call Overleaf as the editor does, and require the expected status
const api = (method, path, body, expected = 204) =>
  page
    .evaluate(
      async ([method, path, body]) => {
        const token = document.querySelector('meta[name="ol-csrfToken"]').content
        const res = await fetch(path, {
          method,
          headers: { 'x-csrf-token': token, 'content-type': 'application/json' },
          body: body && JSON.stringify(body),
        })
        return { status: res.status, text: await res.text() }
      },
      [method, path, body]
    )
    .then(res => {
      assert.equal(res.status, expected, `${method} ${path}: ${res.text.slice(0, 300)}`)
      return /^[[{]/.test(res.text) ? JSON.parse(res.text) : undefined
    })

let project, doc

await step('create admin and log in', async () => {
  await page.goto(`${site}/launchpad`, { waitUntil: 'networkidle' })
  await page.locator('input[name=email]').first().fill(email)
  await page.locator('input[name=password]').first().fill(password)
  // Moves on by itself once the account exists
  await Promise.all([
    page.waitForEvent('framenavigated'),
    page.locator('button[type=submit]').first().click(),
  ])
  await page.waitForLoadState()
  await page.goto(`${site}/login`)
  if (page.url().includes('/login')) {
    await page.fill('input[name=email]', email)
    await page.fill('input[name=password]', password)
    await page.click('button[type=submit]')
    await page.waitForURL(/project|launchpad/)
  }
})

await step('open a new project', async () => {
  await page.goto(`${site}/project`)
  const created = await api('POST', '/project/new', { projectName: 'Test' }, 200)
  project = created.project_id
  await page.goto(`${site}/project/${project}`)
  await page.waitForSelector('.cm-line')
})

await step('sandboxed compile shows a PDF', async () => {
  // The editor compiles by itself when a project is opened
  await page.waitForSelector('.pdfViewer .page canvas', { timeout: 45_000 })
})

await step('comment: write, edit, resolve, reopen, delete', async () => {
  const thread = randomBytes(12).toString('hex')
  const base = `/project/${project}`
  doc = (await api('GET', `${base}/entities`, undefined, 200)).entities && (await docId())
  const threads = () => api('GET', `${base}/threads`, undefined, 200)

  await api('POST', `${base}/thread/${thread}/messages`, { content: 'one' })
  await api('POST', `${base}/thread/${thread}/messages`, { content: 'two' })
  let messages = (await threads())[thread].messages
  assert.deepEqual(messages.map(m => m.content), ['one', 'two'])
  assert.equal(messages[0].user.email, email)

  await api('POST', `${base}/thread/${thread}/messages/${messages[0].id}/edit`, { content: 'new' })
  await api('DELETE', `${base}/thread/${thread}/messages/${messages[1].id}`)
  // Reviewers delete their own messages through a separate route
  await api('POST', `${base}/thread/${thread}/messages`, { content: 'three' })
  const third = (await threads())[thread].messages[1]
  await api('DELETE', `${base}/thread/${thread}/own-messages/${third.id}`)
  messages = (await threads())[thread].messages
  assert.deepEqual(messages.map(m => m.content), ['new'])

  await api('POST', `${base}/doc/${doc}/thread/${thread}/resolve`)
  assert.equal((await threads())[thread].resolved, true)
  await api('POST', `${base}/doc/${doc}/thread/${thread}/reopen`)
  assert.ok(!(await threads())[thread].resolved)
  await api('DELETE', `${base}/doc/${doc}/thread/${thread}`)
  assert.equal((await threads())[thread], undefined)
})

// The open document's id, from the editor itself
function docId() {
  return page.evaluate(() => window.overleaf.unstable.store.get('editor.open_doc_id'))
}

await step('tracked change: type, list, accept', async () => {
  const base = `/project/${project}`
  await api('POST', `${base}/track_changes`, { on_for_guests: false, on_for: { [await userId()]: true } })
  await page.reload()
  await page.waitForSelector('.pdfViewer .page canvas', { timeout: 45_000 })
  await page.locator('.cm-line', { hasText: 'Introduction' }).first().click()
  await page.keyboard.press('End')
  await page.keyboard.type('tracked')

  let changes = []
  for (let i = 0; i < 20 && !changes.length; i++) {
    await page.waitForTimeout(500)
    const ranges = await api('GET', `${base}/ranges`, undefined, 200)
    changes = ranges.flatMap(d => d.ranges.changes ?? [])
  }
  assert.equal(changes.map(c => c.op.i).join(''), 'tracked')
  assert.equal((await api('GET', `${base}/changes/users`, undefined, 200))[0].email, email)
  await api('POST', `${base}/doc/${doc}/changes/accept`, { change_ids: changes.map(c => c.id) })
  const ranges = await api('GET', `${base}/ranges`, undefined, 200)
  assert.equal(ranges.flatMap(d => d.ranges.changes ?? []).length, 0)
})

function userId() {
  return page.evaluate(() => document.querySelector('meta[name="ol-user_id"]').content)
}

await step('symbol palette: 117 symbols, search, insert', async () => {
  await page.locator('.cm-line').nth(2).click()
  await page.keyboard.press('End')
  const toggle = page.locator('button[aria-label*="ymbol"]').first()
  if (!(await toggle.isVisible())) {
    await page.locator('#toolbar-more, button[aria-label*="More"]').first().click()
  }
  await toggle.click()
  await page.waitForSelector('.symbol-palette-item')
  const visible = page.locator('.symbol-palette-item:visible')
  let total = 0
  for (const name of ['Arrows', 'Operators', 'Relations', 'Misc', 'Greek']) {
    await page.locator('.symbol-palette [role=tab]', { hasText: name }).click()
    total += await visible.count()
  }
  assert.equal(total, 117)
  await page.fill('#symbol-palette-input', 'rightarrow')
  await page.waitForFunction(
    () => document.querySelectorAll('.symbol-palette-item').length < 30
  )
  await page.fill('#symbol-palette-input', '')
  await page.locator('button[aria-label="Lowercase Greek letter alpha"]').click()
  await page.waitForFunction(() =>
    document.querySelector('.cm-content').textContent.includes('\\alpha')
  )
})

if (failed && process.env.SCREENSHOT) await page.screenshot({ path: process.env.SCREENSHOT })
await browser.close()
process.exit(failed ? 1 : 0)
