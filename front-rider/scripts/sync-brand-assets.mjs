import { readFileSync, mkdirSync, copyFileSync } from 'node:fs'
import { resolve, dirname } from 'node:path'

// uni-app emits the imported asset reference but can omit the image itself.
// Follow the emitted hash so replacing a logo cannot leave a broken URL.
const output = resolve('dist/build/mp-weixin')
const assets = readFileSync(resolve(output, 'common/assets.js'), 'utf8')
const match = assets.match(/exports\.riderLogo\s*=\s*["'](\/assets\/kuaintu-rider-logo\.[a-zA-Z0-9_-]+\.png)["']/)
if (!match) throw new Error('Cannot locate the emitted rider logo asset')
const target = resolve(output, '.' + match[1])
mkdirSync(dirname(target), { recursive: true })
copyFileSync(resolve('static/images/kuaintu-rider-logo.png'), target)
console.log('Brand asset ready:', match[1])
