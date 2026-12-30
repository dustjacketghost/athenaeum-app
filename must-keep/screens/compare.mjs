// node compare.mjs <before folder> <after folder> <out folder>
// Pairs the screenshots by name. For each one that changed it saves the two side by side, with the
// changed parts boxed, and it lists everything in report.md. Used for the website and the app.
import { createRequire } from 'node:module'
import { mkdirSync, readdirSync, readFileSync, writeFileSync } from 'node:fs'

const { chromium } = createRequire(import.meta.url)('playwright')
const [before, after, out] = process.argv.slice(2)
mkdirSync(out, { recursive: true })
const shots = (folder) => readdirSync(folder).filter((name) => name.endsWith('.png')).map((name) => name.slice(0, -4))
const [olds, news] = [new Set(shots(before)), new Set(shots(after))]
const uri = (folder, name) => `data:image/png;base64,${readFileSync(`${folder}/${name}.png`).toString('base64')}`

const browser = await chromium.launch()
const page = await browser.newPage()
const results = []
for (const name of [...olds].filter((name) => news.has(name)).sort()) {
  const result = await page.evaluate(
    async ([a, b]) => {
      const load = async (src) => {
        const image = new Image()
        image.src = src
        await image.decode()
        return image
      }
      const [x, y] = [await load(a), await load(b)]
      const [w, h] = [Math.max(x.width, y.width), Math.max(x.height, y.height)]
      const pixels = (image) => {
        const context = new OffscreenCanvas(w, h).getContext('2d')
        context.drawImage(image, 0, 0)
        return context.getImageData(0, 0, w, h).data
      }
      const [p, q] = [pixels(x), pixels(y)]
      const cell = 24
      const columns = Math.ceil(w / cell)
      const counts = new Uint16Array(columns * Math.ceil(h / cell))
      for (let i = 0; i < p.length; i += 4) {
        if (Math.abs(p[i] - q[i]) + Math.abs(p[i + 1] - q[i + 1]) + Math.abs(p[i + 2] - q[i + 2]) > 48) {
          const n = i / 4
          counts[Math.floor(Math.floor(n / w) / cell) * columns + Math.floor((n % w) / cell)]++
        }
      }
      const changed = [...counts.keys()].filter((i) => counts[i] > 3)
      if (!changed.length) return { share: 0 }
      const canvas = document.createElement('canvas')
      canvas.width = w * 2 + 24
      canvas.height = h
      const context = canvas.getContext('2d')
      context.fillStyle = '#888'
      context.fillRect(0, 0, canvas.width, h)
      context.drawImage(x, 0, 0)
      context.drawImage(y, w + 24, 0)
      context.fillStyle = 'rgba(255, 0, 170, 0.22)'
      for (const i of changed) {
        for (const left of [0, w + 24]) context.fillRect(left + (i % columns) * cell, Math.floor(i / columns) * cell, cell, cell)
      }
      return { share: changed.length / counts.length, image: canvas.toDataURL('image/png').split(',')[1] }
    },
    [uri(before, name), uri(after, name)],
  )
  if (result.image) writeFileSync(`${out}/${name}.png`, Buffer.from(result.image, 'base64'))
  results.push({ name, share: result.share })
}
await browser.close()

const changed = results.filter((r) => r.share).sort((a, b) => b.share - a.share)
const missing = [...olds].filter((name) => !news.has(name))
const lines = [
  `# Screens compared: ${results.length}, changed: ${changed.length}`,
  '',
  ...missing.map((name) => `- **${name}: could not be opened any more**`),
  ...changed.map((r) => `- ${name(r)}`),
  '',
  `Same as before: ${results.filter((r) => !r.share).map((r) => r.name).join(', ') || 'none'}`,
  '',
]
function name(r) {
  return `${r.name}: ${Math.max(1, Math.round(r.share * 100))}% of the screen (${r.name}.png, before on the left)`
}
writeFileSync(`${out}/report.md`, lines.join('\n'))
console.log(lines.join('\n'))
process.exit(missing.length ? 1 : 0)
