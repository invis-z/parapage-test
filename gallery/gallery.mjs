import { list, inventory, preview, collect, compress, upload } from './templates.mjs'
import { borrowTheme } from './theme.mjs'

const $ = selector => document.querySelector(selector)
const gallery = $('#gallery')
const query = $('#query')
const order = $('#order')
const pictures = new Set()
let items = []

function element(tag, text = '', cls = '') {
  const node = document.createElement(tag)
  node.textContent = text
  if (cls) node.className = cls
  return node
}

function art(item) {
  const fallback = element('span', item.title, 'fallback')
  if (!item.previewURL) return fallback
  const img = new Image()
  img.alt = ''
  img.onerror = () => img.replaceWith(fallback)
  img.src = item.previewURL
  return img
}

function titleOf(item) {
  const stem = item.is_dir ? item.name : item.name.slice(0, -4)
  const words = stem.replace(/[_-]+/g, ' ').trim() || stem
  return words.charAt(0).toUpperCase() + words.slice(1)
}

// --- The page ---

const plain = s => s.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().trim()
const byName = (a, b) => a.localeCompare(b, undefined, { numeric: true })

function card(item) {
  const box = element('div', '', 'card')
  const use = element('button', '', 'use')
  use.setAttribute('aria-label', `Use template ${item.title}`)
  item.thumb = element('span', '', 'thumb')
  item.thumb.append(art(item))
  const meta = element('span', '', 'meta')
  meta.append(element('strong', item.title))
  meta.append(element('small', item.name + (item.is_dir ? '/' : '')))
  use.append(item.thumb, meta)
  use.onclick = () => openUse(item)
  box.append(use)
  return box
}

function render() {
  const wanted = plain(query.value)
  const shown = items.filter(i => plain(`${i.title} ${i.name}`).includes(wanted))
  if (order.selectedIndex) {
    shown.sort((a, b) => byName(a.title, b.title) * (order.selectedIndex === 1 ? 1 : -1))
  }
  gallery.replaceChildren(...shown.map(card))
  if (!shown.length) {
    gallery.append(
      element('p', items.length ? 'No matching templates.' : 'No templates yet. Add a folder or ZIP to the template folder, then reload this page.')
    )
  }
}

// --- New project ---

const useDialog = $('#useDialog')
const create = useDialog.querySelector('.go')
const cancel = $('#cancel')
const nameField = $('#name')
const msg = $('#msg')
let chosen
let busy = false
let visit
let created

async function openUse(item) {
  chosen = item
  created = null
  visit = new AbortController()
  const { signal } = visit
  $('#paper').replaceChildren(art(item))
  $('#copy').textContent = `Start with a separate copy of “${item.title}”.`
  nameField.value = item.title.slice(0, 120)
  $('#files').replaceChildren()
  msg.textContent = ''
  create.disabled = true
  create.textContent = 'Create project'
  nameField.disabled = false
  cancel.textContent = 'Cancel'
  useDialog.showModal()
  nameField.select()
  try {
    if (item.is_dir) {
      msg.textContent = 'Reading files…'
      const files = await inventory(item.name, signal)
      if (signal.aborted) return
      $('#files').replaceChildren(...files.map(f => element('li', f.path)))
      msg.textContent = ''
    } else {
      $('#files').append(element('li', `${item.name} · ZIP uploaded unchanged`))
    }
    create.disabled = false
  } catch (err) {
    if (!signal.aborted) msg.textContent = err.message
  }
}

useDialog.querySelector('form').onsubmit = async event => {
  event.preventDefault()
  if (busy || create.disabled) return
  if (created) return location.assign(created)
  const name = nameField.value.trim()
  if (!name || /[\\/]/.test(name)) {
    msg.textContent = 'Enter a name without slashes.'
    return
  }
  busy = create.disabled = cancel.disabled = nameField.disabled = true
  let sending = false
  try {
    msg.textContent = 'Reading template…'
    const data = await collect(chosen, visit.signal, text => (msg.textContent = text))
    msg.textContent = 'Compressing files…'
    const zip = chosen.is_dir ? await compress(data) : data
    sending = true
    msg.textContent = 'Creating project…'
    const { path, renamed } = await upload(zip, name)
    created = path
    if (renamed) return location.assign(path)
    msg.textContent = 'Project created. Please rename it from Projects.'
    create.textContent = 'Open project'
    cancel.textContent = 'Close'
  } catch (err) {
    msg.textContent = err.message + (sending ? ' Check Projects before retrying.' : '')
  } finally {
    busy = create.disabled = cancel.disabled = false
    nameField.disabled = !!created
  }
}
useDialog.oncancel = event => {
  if (busy) event.preventDefault()
}
useDialog.onclose = () => visit?.abort()
cancel.onclick = () => useDialog.close()

// --- Start ---

async function loadPictures(rows) {
  const queue = items.filter(i => i.is_dir || rows.some(r => r.name === i.image))
  async function next() {
    while (queue.length) {
      const item = queue.shift()
      try {
        const data = await preview(item.image)
        if (!data) continue
        item.previewURL = URL.createObjectURL(data)
        pictures.add(item.previewURL)
        item.thumb?.replaceChildren(art(item))
        if (useDialog.open && chosen === item) $('#paper').replaceChildren(art(item))
      } catch {} // A picture is optional.
    }
  }
  await Promise.all(Array.from({ length: 4 }, next))
}

async function start() {
  gallery.append(element('p', 'Loading templates…'))
  const rows = await list()
  items = rows
    .filter(r => r.is_dir || /\.zip$/i.test(r.name))
    .map(r => ({ ...r, image: r.is_dir ? `${r.name}/preview.png` : `${r.name.slice(0, -4)}.png` }))
    .sort((a, b) => Date.parse(b.mod_time) - Date.parse(a.mod_time))
  for (const item of items) item.title = titleOf(item)
  render()
  await loadPictures(rows)
}

document.body.classList.add('loading')
const show = () => document.body.classList.remove('loading')
setTimeout(show, 2000) // Never wait long for the looks
borrowTheme()
  .then(name => name && ($('#brand').textContent = name))
  .catch(() => {})
  .finally(show)

query.oninput = order.onchange = render
addEventListener('pagehide', () => pictures.forEach(u => URL.revokeObjectURL(u)))
addEventListener('pageshow', event => {
  if (event.persisted) location.reload()
})
start().catch(err => {
  const line = element('p', `${err.message} `)
  line.append(Object.assign(element('a', 'Sign in to Overleaf'), { href: '/login' }))
  gallery.replaceChildren(line)
})
