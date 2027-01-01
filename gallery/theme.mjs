// Borrow colours, fonts and light/dark mode from the installed Overleaf, so the
// gallery keeps matching it after updates. Takes only its CSS variables and
// fonts, never its page styles. Without them, gallery.css has its own colours.
const isGlobal = selector =>
  selector.split(',').every(s => /^\s*(:root|html|body|\[data-theme=[^\]]*\])\s*$/.test(s))

function variables(rules) {
  let css = ''
  for (const rule of rules) {
    if (rule instanceof CSSFontFaceRule) css += rule.cssText
    else if (rule instanceof CSSStyleRule && isGlobal(rule.selectorText)) {
      const names = [...rule.style].filter(name => name.startsWith('--'))
      css += `${rule.selectorText}{${names.map(n => `${n}:${rule.style.getPropertyValue(n)}`).join(';')}}`
    }
  }
  return css
}

function follow(setting) {
  const prefersDark = matchMedia('(prefers-color-scheme: dark)')
  const apply = () => {
    const dark = setting === 'system' ? prefersDark.matches : setting !== 'light'
    // Overleaf's name for its dark theme is "default"
    document.body.dataset.theme = dark ? 'default' : 'light'
    document.documentElement.style.colorScheme = dark ? 'dark' : 'light'
  }
  apply()
  prefersDark.addEventListener('change', apply)
}

export async function borrowTheme() {
  const res = await fetch('/project', { credentials: 'same-origin' })
  const page = new DOMParser().parseFromString(await res.text(), 'text/html')
  const link = [...page.querySelectorAll('link[rel=stylesheet]')]
    .map(el => el.getAttribute('href'))
    .find(href => /^\/stylesheets\/main-style/.test(href))
  if (link) {
    const baseURL = new URL(link, location).href
    const theirs = new CSSStyleSheet({ baseURL })
    theirs.replaceSync(await (await fetch(link)).text())
    const sheet = new CSSStyleSheet({ baseURL })
    sheet.replaceSync(variables(theirs.cssRules))
    document.adoptedStyleSheets = [sheet]
  }
  follow(page.body.dataset.initialTheme || 'light')
  const settings = page.querySelector('meta[name="ol-ExposedSettings"]')?.content
  return settings ? JSON.parse(settings).appName : undefined
}
