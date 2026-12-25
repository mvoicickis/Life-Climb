// Paper confetti on one canvas: it jumps up from one point, spreads and falls down slowly.
// The canvas belongs to who calls. When it leaves the page, the drawing stops by itself.
const PIECES = 90
const LAST_MS = 3000
const FALL = 620
const COLORS = [ "#57d35b", "#60a5fa", "#a78bfa", "#facc15", "#fb7185", "#ffffff" ]

export function throwConfetti(canvas, { x, y }) {
  const sharp = Math.min(window.devicePixelRatio || 1, 2)
  const width = window.innerWidth
  const height = window.innerHeight
  canvas.className = "lp-confetti"
  canvas.setAttribute("aria-hidden", "true")
  canvas.width = width * sharp
  canvas.height = height * sharp
  const paper = canvas.getContext("2d")
  if (!paper) return

  const pieces = Array.from({ length: PIECES }, (_, index) => {
    const turn = Math.PI * (1.08 + Math.random() * 0.84)
    const speed = width * (0.45 + Math.random() * 1.25)
    return {
      color: COLORS[index % COLORS.length],
      size: 5 + Math.random() * 4,
      right: Math.cos(turn) * speed,
      up: Math.sin(turn) * speed,
      spin: Math.random() * 6,
      swing: Math.random() * 6
    }
  })

  const start = performance.now()
  const draw = (now) => {
    const age = now - start
    if (!canvas.isConnected || age > LAST_MS) return paper.clearRect(0, 0, canvas.width, canvas.height)

    const time = Math.max(0, age) / 1000
    // The air stops the paper, so it flies fast first and then only falls.
    const way = (1 - Math.exp(-3.2 * time)) / 3.2
    paper.setTransform(sharp, 0, 0, sharp, 0, 0)
    paper.clearRect(0, 0, width, height)
    paper.globalAlpha = Math.min(1, (LAST_MS - age) / 700)
    pieces.forEach((piece) => {
      const fall = FALL * (time - way) / 3.2
      paper.save()
      paper.translate(x + piece.right * way + Math.sin(piece.swing + time * 4) * 6 * Math.min(1, time), y + piece.up * way + fall)
      paper.rotate(piece.spin + time * 3)
      paper.scale(1, Math.cos(piece.swing + time * 7))
      paper.fillStyle = piece.color
      paper.fillRect(-piece.size / 2, -piece.size * 0.8, piece.size, piece.size * 1.6)
      paper.restore()
    })
    window.requestAnimationFrame(draw)
  }
  window.requestAnimationFrame(draw)
}
