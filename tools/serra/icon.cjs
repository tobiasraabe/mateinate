// The SVG, PNG and ICO share the same source artwork as the window.
const fs = require('node:fs')
const path = require('node:path')
const { Resvg } = require('@resvg/resvg-js')
const assets = path.resolve(__dirname, '../../assets')

function illustration(name) {
  return fs.readFileSync(path.join(assets, 'serra', name + '.svg'), 'utf8')
    .replaceAll('\r', '').split('\n').slice(1, -2).join('\n')
}

function icon(compact) {
  const gourd = illustration('gourd')
  const body = compact ? gourd.split('\n').filter(line => !line.includes('#ffce78') &&
    !line.includes('#dc8141')).join('\n').replace('stroke-width="9"', 'stroke-width="13"')
    .replace('stroke-width="5"', 'stroke-width="7"') : gourd
  return `<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 128 128">
  <defs>
    <clipPath id="tile"><rect width="128" height="128" rx="29"/></clipPath>
  </defs>
  <g clip-path="url(#tile)">
    <path fill="#14223e" d="M0 0h128v128H0z"/>
    <circle cx="60" cy="68" r="52" fill="#ffc957"/>
    <path fill="#ed9360" d="M0 54Q26 47 74 79L128 100V128H0Z"/>
    <path fill="#81904b" d="M0 99Q82 52 128 58V128H0Z"/>
    <path fill="#163e30" d="M0 68Q60 102 128 78V128H0Z"/>
    <g transform="translate(6 3)">
${body}
${illustration('yerba')}
${compact ? '      <path d="M21 86Q56 99 91 86" fill="none" stroke="#ffce78" stroke-width="6"/>' : ''}
    </g>
  </g>
</svg>
`
}

function png(size) {
  return new Resvg(icon(size <= 32), {fitTo: {mode: 'width', value: size}}).render().asPng()
}

// ICONDIR followed by seven ICONDIRENTRY records and their PNG payloads.
const sizes = [16, 24, 32, 48, 64, 128, 256]
const header = Buffer.alloc(6 + 16 * sizes.length)
header.writeUInt16LE(1, 2)
header.writeUInt16LE(sizes.length, 4)
let offset = header.length
const images = sizes.map((size, i) => {
  const data = png(size)
  const pos = 6 + 16 * i
  header[pos] = header[pos + 1] = size === 256 ? 0 : size
  header.writeUInt16LE(1, pos + 4)
  header.writeUInt16LE(32, pos + 6)
  header.writeUInt32LE(data.length, pos + 8)
  header.writeUInt32LE(offset, pos + 12)
  offset += data.length
  return data
})
fs.writeFileSync(path.join(assets, 'mateinate.svg'), icon(false))
fs.writeFileSync(path.join(assets, 'mateinate-512.png'), png(512))
fs.writeFileSync(path.join(assets, 'mateinate.ico'), Buffer.concat([header, ...images]))
