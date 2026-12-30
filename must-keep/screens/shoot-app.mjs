// node shoot-app.mjs <built web version> <website address> <out folder>
// Serves the app with the website behind it, signs in as website.py's made-up reader and takes the
// screens in app.json, reaching each one by the names screen readers get.
import { createRequire } from 'node:module'
import { createReadStream, existsSync, mkdirSync, readFileSync, statSync } from 'node:fs'
import http from 'node:http'
import { extname, join, resolve } from 'node:path'

const { chromium } = createRequire(import.meta.url)('playwright')
const [folder, site, out] = process.argv.slice(2)
mkdirSync(out, { recursive: true })
const screens = JSON.parse(readFileSync(new URL('app.json', import.meta.url)))
const root = resolve(folder)
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.json': 'application/json', '.wasm': 'application/wasm', '.png': 'image/png' }

const server = http.createServer((request, response) => {
  const path = decodeURIComponent(request.url.split('?')[0])
  const file = join(root, path === '/' ? 'index.html' : path)
  if (request.method === 'GET' && file.startsWith(root) && existsSync(file) && statSync(file).isFile()) {
    response.writeHead(200, { 'content-type': TYPES[extname(file)] ?? 'application/octet-stream' })
    return createReadStream(file).pipe(response)
  }
  const { hostname, port, host } = new URL(site)
  const onward = http.request({ hostname, port, path: request.url, method: request.method, headers: { ...request.headers, host } }, (answer) => {
    response.writeHead(answer.statusCode, answer.headers)
    answer.pipe(response)
  })
  onward.on('error', () => response.writeHead(502).end())
  request.pipe(onward)
})
await new Promise((ready) => server.listen(6272, '127.0.0.1', ready))
const address = 'http://127.0.0.1:6272/'

const browser = await chromium.launch()
const context = await browser.newContext({
  viewport: { width: 412, height: 892 },
  colorScheme: 'dark',
  locale: 'en-US',
  timezoneId: 'America/Chicago',
  serviceWorkers: 'block',
})

async function open(page) {
  await page.goto(address)
  // Flutter only draws its accessible tree once it is asked to.
  await page.waitForSelector('flt-semantics-placeholder', { state: 'attached', timeout: 60000 })
  await page.evaluate(() => document.querySelector('flt-semantics-placeholder').click())
  await page.waitForTimeout(5000)
}

async function tap(page, name) {
  const exact = new RegExp(`(^|\\s)(?:${name})($|[\\s,.])`)
  const choices = [page.getByRole('tab', { name: exact }), page.getByRole('button', { name: exact }), page.getByLabel(exact), page.getByText(exact)]
  for (let wait = 0; wait < 12; wait++) {
    for (const choice of choices) {
      const box = await choice.first().boundingBox({ timeout: 100 }).catch(() => null)
      if (!box) continue
      await page.mouse.click(box.x + box.width / 2, box.y + box.height / 2)
      return page.waitForTimeout(3000)
    }
    await page.waitForTimeout(500)
  }
  throw new Error(`nothing named "${name}"`)
}

async function type(page, name, text) {
  await page.getByRole('textbox', { name }).click()
  // The first letter is lost while the box is still opening.
  await page.waitForTimeout(800)
  await page.keyboard.type(text, { delay: 30 })
}

const first = await context.newPage()
await open(first)
await first.screenshot({ path: `${out}/sign-in.png` })
await type(first, 'Username', 'reader')
await type(first, 'Password', 'MadeUp-Pass-1')
await tap(first, 'Sign In')
await first.getByRole('tab', { name: 'Settings' }).waitFor({ state: 'attached', timeout: 20000 })

const failed = []
const queue = [...screens]
async function work(page) {
  for (let screen = queue.shift(); screen; screen = queue.shift()) {
    try {
      await open(page)
      for (const name of screen.tap) await tap(page, name)
      await page.waitForTimeout(1500)
      await page.screenshot({ path: `${out}/${screen.name}.png` })
    } catch (error) {
      failed.push(`${screen.name}: ${String(error.message).split('\n')[0]}`)
      await page.screenshot({ path: `${out}/failed-${screen.name}.jpg`, type: 'jpeg' }).catch(() => {})
    }
  }
}
await Promise.all([first, await context.newPage(), await context.newPage()].map(work))
await browser.close()
server.close()
console.log(`${screens.length + 1 - failed.length} screens taken`)
for (const line of failed) console.log(`Not taken: ${line}`)
