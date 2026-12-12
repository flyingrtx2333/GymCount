// Offline artwork build. Requires Node and Playwright with Chromium installed.
// Run node scripts/bake-ponytail.cjs from the repository root, not during an Xcode build.
const fs = require('node:fs')
const path = require('node:path')
const { chromium } = require('playwright')
const design = path.join(__dirname, '../design/training-companion/ponytail')
const catalog = path.join(__dirname, '../GymCount iOS/TrainingArtwork.xcassets')
async function bake(browser) {
  const page = await browser.newPage()
  await page.route('**/*', (route) => {
    const url = new URL(route.request().url())
    if (url.origin !== 'http://studio.local') return route.abort()
    if (url.pathname === '/')
      return route.fulfill({
        contentType: 'text/html',
        body: '<!doctype html><script src="rig.js"></script>',
      })
    const name = path.basename(url.pathname)
    if (!['rig.js', 'coat.png', 'face.png', 'shoe.png'].includes(name)) return route.abort()
    return route.fulfill({ path: path.join(design, name) })
  })
  await page.goto('http://studio.local/')
  const names = await page.evaluate(async () => {
    await Lili.ready
    return Lili.clips
  })
  const rig = path.join(catalog, 'CompanionStudio-rig.dataset/tracks.json')
  // Leave clips owned by other artwork sources intact.
  const tracks = fs.existsSync(rig) ? JSON.parse(fs.readFileSync(rig, 'utf8')) : {}
  const results = new Map()
  for (const name of [...names, 'head', 'still']) {
    const { data, track } = await page.evaluate((name) => {
      const head = name === 'head',
        still = name === 'still'
      const columns = still ? 1 : 6,
        tile = still ? 360 : head ? 160 : 240,
        layers = still || head ? 1 : 2
      const sheet = document.createElement('canvas')
      sheet.width = columns * tile
      sheet.height = sheet.width * layers
      const ctx = sheet.getContext('2d', { willReadFrequently: true })
      ctx.imageSmoothingQuality = 'high'
      const part = document.createElement('canvas')
      part.width = part.height = 2 * tile
      const g = part.getContext('2d', { willReadFrequently: true })
      const track = []
      for (let z = 0; z < layers; z++)
        for (let i = 0; i < columns * columns; i++) {
          const size = part.width,
            x = (i % columns) * tile,
            y = (Math.floor(i / columns) + columns * z) * tile
          g.clearRect(0, 0, size, size)
          if (head) Lili.headTile(g, i, size)
          else if (still) Lili.draw(g, size, size, 'idle', 0.04)
          else {
            const pose = Lili.draw(g, size, size, name, i / (columns * columns - 1), z ? 'front' : 'back')
            if (!z) track.push(pose)
          }
          ctx.drawImage(part, x, y, tile, tile)
          const bytes = ctx.getImageData(x, y, tile, tile).data
          let margin = tile
          for (let j = 3; j < bytes.length; j += 4)
            if (bytes[j] > 30) {
              const n = (j - 3) / 4,
                col = n % tile,
                row = Math.floor(n / tile)
              margin = Math.min(margin, col, row, tile - 1 - col, tile - 1 - row)
            }
          if (margin < 2 || margin === tile) throw Error('Empty or clipped ' + [name, z, i, margin].join('/'))
        }
      const data = sheet.toDataURL(still ? 'image/png' : 'image/webp', 0.96).split(',')[1]
      return { data, track }
    }, name)
    const file =
      name === 'still'
        ? 'TrainingCompanion-idle.imageset/sprite.png'
        : 'CompanionStudio-' + name + '.dataset/atlas.webp'
    const bytes = Buffer.from(data, 'base64')
    if (name !== 'still' && bytes.toString('ascii', 8, 12) !== 'WEBP') throw Error('WebP encoder unavailable')
    if (track.length)
      tracks[name] = track.map((pose) =>
        Object.fromEntries(Object.entries(pose).map(([key, n]) => [key, Number(n.toFixed(6))])),
      )
    results.set(file, bytes)
  }
  for (const [file, data] of results) fs.writeFileSync(path.join(catalog, file), data)
  fs.writeFileSync(rig, JSON.stringify(tracks) + '\n')
  console.log('Validated and packed ' + names.length + ' clips of 36 poses, hair, expressions and still.')
}
;(async () => {
  const browser = await chromium.launch({ executablePath: process.env.CHROMIUM_PATH || undefined })
  try {
    await bake(browser)
  } finally {
    await browser.close()
  }
})().catch((err) => {
  console.error(err)
  process.exitCode = 1
})
