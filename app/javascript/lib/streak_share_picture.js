const FONT_UI = "Nunito, sans-serif"
const W = 1080
const H = 1350
const INK = "#0f172a"
const GREEN = "#2f8f38"
const GREY = "#475569"
const MAX_HEADLINE_W = 984

function loadImage(src) {
  return new Promise((resolve, reject) => {
    const img = new Image()
    img.onload = () => resolve(img)
    img.onerror = () => reject(new Error(`Failed to load image: ${src}`))
    img.src = src
  })
}

async function loadImageDecoded(src) {
  const img = await loadImage(src)
  await img.decode()
  return img
}

async function loadFontSafely(spec) {
  try {
    await Promise.race([
      document.fonts.load(spec),
      new Promise((resolve) => window.setTimeout(resolve, 1000))
    ])
  } catch (_error) {
    // Font failure must not stop the picture.
  }
}

function drawImageCover(ctx, img, dx, dy, dw, dh) {
  const imgRatio = img.naturalWidth / img.naturalHeight
  const destRatio = dw / dh
  let sx
  let sy
  let sw
  let sh

  if (imgRatio > destRatio) {
    sh = img.naturalHeight
    sw = sh * destRatio
    sx = (img.naturalWidth - sw) / 2
    sy = 0
  } else {
    sw = img.naturalWidth
    sh = sw / destRatio
    sx = 0
    sy = (img.naturalHeight - sh) / 2
  }

  ctx.drawImage(img, sx, sy, sw, sh, dx, dy, dw, dh)
}

function blobToBase64(blob) {
  return new Promise((resolve, reject) => {
    const reader = new FileReader()
    reader.onload = () => {
      const result = String(reader.result || "")
      const comma = result.indexOf(",")
      resolve(comma >= 0 ? result.slice(comma + 1) : result)
    }
    reader.onerror = () => reject(reader.error || new Error("FileReader failed"))
    reader.readAsDataURL(blob)
  })
}

export async function buildStreakSharePicture({
  days,
  animalSrc,
  mountainSrc,
  logoSrc,
  brand,
  words,
  line
}) {
  const [ animal, mountain, logo ] = await Promise.all([
    loadImageDecoded(animalSrc),
    loadImageDecoded(mountainSrc),
    loadImageDecoded(logoSrc)
  ])

  await Promise.all([
    loadFontSafely("900 184px Nunito"),
    loadFontSafely("800 48px Nunito")
  ])

  const canvas = document.createElement("canvas")
  canvas.width = W
  canvas.height = H
  const ctx = canvas.getContext("2d")
  ctx.textBaseline = "alphabetic"

  ctx.drawImage(mountain, 0, -104, W, 1620)

  ctx.font = `900 44px ${FONT_UI}`
  const brandWidth = ctx.measureText(brand).width
  ctx.fillStyle = "#fff"
  ctx.beginPath()
  ctx.roundRect(48, 48, 112 + brandWidth + 40, 108, 54)
  ctx.fill()
  ctx.save()
  ctx.beginPath()
  ctx.arc(102, 102, 40, 0, Math.PI * 2)
  ctx.clip()
  ctx.drawImage(logo, 62, 62, 80, 80)
  ctx.restore()
  ctx.fillStyle = INK
  ctx.textAlign = "left"
  ctx.font = `900 44px ${FONT_UI}`
  ctx.fillText(brand, 160, 117)

  ctx.fillStyle = "#fff"
  ctx.beginPath()
  ctx.roundRect(0, 858, W, 560, [ 72, 72, 0, 0 ])
  ctx.fill()

  ctx.beginPath()
  ctx.arc(540, 848, 164, 0, Math.PI * 2)
  ctx.fill()
  ctx.save()
  ctx.beginPath()
  ctx.arc(540, 848, 150, 0, Math.PI * 2)
  ctx.clip()
  drawImageCover(ctx, animal, 390, 698, 300, 300)
  ctx.restore()

  const number = String(days)
  let numSize = 184
  let wordSize = 92
  const gap = 28

  const measureHeadline = () => {
    ctx.font = `900 ${numSize}px ${FONT_UI}`
    const nw = ctx.measureText(number).width
    ctx.font = `900 ${wordSize}px ${FONT_UI}`
    const ww = ctx.measureText(words).width
    return { nw, ww }
  }

  let { nw, ww } = measureHeadline()
  const total = nw + gap + ww
  if (total > MAX_HEADLINE_W) {
    const factor = MAX_HEADLINE_W / total
    numSize = Math.floor(numSize * factor)
    wordSize = Math.floor(wordSize * factor)
    ;({ nw, ww } = measureHeadline())
  }

  const x = (W - (nw + gap + ww)) / 2
  ctx.font = `900 ${numSize}px ${FONT_UI}`
  ctx.fillStyle = GREEN
  ctx.fillText(number, x, 1184)
  ctx.font = `900 ${wordSize}px ${FONT_UI}`
  ctx.fillStyle = INK
  ctx.fillText(words, x + nw + gap, 1184)

  ctx.textAlign = "center"
  ctx.font = `800 48px ${FONT_UI}`
  ctx.fillStyle = GREY
  ctx.fillText(line, 540, 1272)

  const blob = await new Promise((resolve, reject) => {
    canvas.toBlob((value) => {
      if (!value) reject(new Error("canvas.toBlob returned null"))
      else resolve(value)
    }, "image/jpeg", 0.9)
  })

  const base64 = await blobToBase64(blob)
  const file = new File([ blob ], "life-climb.jpg", { type: "image/jpeg" })
  return { file, base64 }
}
