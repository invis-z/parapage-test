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
  ignoreHTTPSErrors: true, // the test's own certificate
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

await step('gallery is closed when signed out', async () => {
  await page.goto(`${site}/templates/`)
  assert.equal(new URL(page.url()).pathname, '/login')
  const res = await page.request.get(`${site}/templates/raw/my-letter/main.tex`)
  assert.equal(res.status(), 401)
})

await step('create admin and log in', async () => {
  await page.goto(`${site}/launchpad`, { waitUntil: 'networkidle' })
  await page.locator('input[name=email]').first().fill(email)
  await page.locator('input[name=password]').first().fill(password)
  await Promise.all([
    page.waitForResponse(r => r.request().method() === 'POST' && r.ok()),
    page.locator('button[type=submit]').first().click(),
  ])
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

// Create a project from a template and return its files
async function fromTemplate(card, name) {
  await page.goto(`${site}/project`)
  await page.locator('a[href="/templates/"]').first().click()
  await page.getByRole('button', { name: `Use template ${card}` }).click()
  const files = page.locator('#files li')
  await files.first().waitFor()
  const listed = await files.allTextContents()
  await page.fill('#name', name)
  await page.click('form .go')
  await page.waitForURL(/\/project\/[0-9a-f]{24}$/)
  await page.waitForSelector('.cm-line')
  assert.ok((await page.title()).startsWith(name), `title: ${await page.title()}`)
  const id = page.url().split('/').pop()
  const { entities } = await api('GET', `/project/${id}/entities`, undefined, 200)
  return { listed, entities: entities.map(e => e.path).sort() }
}

await step('gallery: folder, with preview and the chosen name', async () => {
  await page.goto(`${site}/templates/`)
  await page.waitForSelector('.card img')
  assert.equal(await page.locator('.card').count(), 2)
  if (process.env.GALLERY_SCREENSHOT) {
    await page.screenshot({ path: process.env.GALLERY_SCREENSHOT })
  }
  const { listed, entities } = await fromTemplate('My letter', 'Letter to Bob')
  assert.deepEqual(listed, ['logo.png', 'main.tex', 'parts/body.tex'])
  assert.deepEqual(entities, ['/logo.png', '/main.tex', '/parts/body.tex'])
})

await step('gallery: ZIP', async () => {
  const { entities } = await fromTemplate('Report', 'Annual report')
  assert.deepEqual(entities, ['/main.tex', '/parts/body.tex'])
})

const openGallery = async () => {
  await page.goto(`${site}/templates/`)
  await page.locator('.card').first().waitFor()
}

await step('gallery: looks follow Overleaf, light and dark', async () => {
  const look = async () => {
    await openGallery()
    await page.waitForFunction(() => !document.body.classList.contains('loading'))
    return page.evaluate(() => ({
      background: getComputedStyle(document.body).backgroundColor,
      overleaf: getComputedStyle(document.body).getPropertyValue('--bg-primary-themed').trim(),
      font: document.fonts.check('14px "Noto Sans"') && document.fonts.size > 0,
    }))
  }
  const setTheme = async theme => {
    await page.goto(`${site}/project`)
    await api('POST', '/user/settings', { overallTheme: theme }, 200)
  }
  await setTheme('')
  const dark = await look()
  if (process.env.GALLERY_SCREENSHOT) {
    await page.waitForSelector('.card img')
    await page.screenshot({ path: process.env.GALLERY_SCREENSHOT.replace('.png', '-dark.png') })
  }
  await setTheme('light-')
  const light = await look()
  for (const l of [dark, light]) assert.ok(l.overleaf && l.font, JSON.stringify(l))
  assert.notEqual(dark.background, light.background)
})

if (failed && process.env.SCREENSHOT) await page.screenshot({ path: process.env.SCREENSHOT })
await browser.close()
process.exit(failed ? 1 : 0)
