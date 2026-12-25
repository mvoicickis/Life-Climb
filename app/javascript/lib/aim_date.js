// "Aim for a date": the day a climber wants to finish a camp, as "2027-01-08".
// Everything is counted on the clock of the phone in their hand.
const DAY_MS = 24 * 60 * 60 * 1000
const FAR_AWAY_DAYS = 300

// Noon, so a change to summer time can never move the day.
function noon(year, month, day) {
  return new Date(year, month, day, 12)
}

function read(iso) {
  const [ year, month, day ] = iso.split("-").map(Number)
  return noon(year, month - 1, day)
}

function write(date) {
  const two = (number) => String(number).padStart(2, "0")
  return `${date.getFullYear()}-${two(date.getMonth() + 1)}-${two(date.getDate())}`
}

function part(date, options) {
  const lang = document.documentElement.lang || "en"
  return date.toLocaleDateString(lang === "en" ? "en-GB" : lang, options)
}

export function inDays(count, today = new Date()) {
  return write(noon(today.getFullYear(), today.getMonth(), today.getDate() + count))
}

// 31 January + 1 month = the last day of February, not a day in March.
export function inOneMonth(today = new Date()) {
  const lastDay = noon(today.getFullYear(), today.getMonth() + 2, 0).getDate()
  return write(noon(today.getFullYear(), today.getMonth() + 1, Math.min(today.getDate(), lastDay)))
}

export function daysTo(iso, today = new Date()) {
  return Math.round((read(iso) - noon(today.getFullYear(), today.getMonth(), today.getDate())) / DAY_MS)
}

// "8 January", and the year too when it is far away.
export function dayName(iso) {
  const far = Math.abs(daysTo(iso)) > FAR_AWAY_DAYS
  return part(read(iso), { day: "numeric", month: "long", ...(far && { year: "numeric" }) })
}

export function weekdayName(iso) {
  return part(read(iso), { weekday: "long" })
}

// "14 days to go". Nothing once the day has passed: a date never tells anyone they are late.
export function daysLeft(iso, words) {
  const days = daysTo(iso)
  if (days < 0) return ""
  if (days === 0) return words.today
  return days === 1 ? words.one : words.other.replace("%{count}", days)
}
