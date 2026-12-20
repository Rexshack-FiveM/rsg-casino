const root = document.getElementById('casino')
const S = { labels: {}, mode: null, chips: 0, cash: 0, bank: 0, tab: 'buy', table: null, chipAmount: 0, busy: false, spinning: false, timer: null, left: 0 }

const t = (key, ...args) => {
  let text = S.labels[key] ?? key
  for (const a of args) text = text.replace('%s', a)
  return text
}

function h(tag, props, ...kids) {
  const el = document.createElement(tag)
  for (const [k, v] of Object.entries(props || {})) {
    if (v === undefined || v === null || v === false) continue
    if (k === 'class') el.className = v
    else if (k === 'text') el.textContent = v
    else if (k === 'style') el.style.cssText = v
    else if (k.startsWith('on')) el.addEventListener(k.slice(2), v)
    else if (k.includes('-')) el.setAttribute(k, v)
    else el[k] = v
  }
  for (const kid of kids.flat()) if (kid !== null && kid !== undefined && kid !== false) el.append(kid)
  return el
}

const svgEl = (tag, attrs, ...kids) => {
  const el = document.createElementNS('http://www.w3.org/2000/svg', tag)
  for (const [k, v] of Object.entries(attrs || {})) el.setAttribute(k, v)
  for (const kid of kids) if (kid) el.append(kid)
  return el
}

async function post(name, data = {}) {
  try {
    const res = await fetch(`https://${GetParentResourceName()}/${name}`, { method: 'POST', body: JSON.stringify(data) })
    return (await res.json()) || {}
  } catch {
    return { ok: false, err: 'err_generic' }
  }
}

const num = n => Number(n || 0).toLocaleString()

function toast(text, good) {
  document.querySelectorAll('.toast').forEach(el => el.remove())
  const el = h('div', { class: good ? 'toast good' : 'toast', text })
  document.body.append(el)
  setTimeout(() => el.remove(), 2600)
}
const failed = r => toast(t((r && r.err) || 'err_generic'))

function stopTimer() { if (S.timer) { clearInterval(S.timer); S.timer = null } }

function frame(title, small, ...content) {
  stopTimer()
  if (S.keyHandler) { document.removeEventListener('keydown', S.keyHandler); S.keyHandler = null }
  root.replaceChildren(h('div', { class: 'win' + (small === true ? ' small' : small ? ' ' + small : ''), role: 'dialog', 'aria-label': title },
    h('div', { class: 'head' },
      h('h1', { text: title }),
      h('span', { class: 'pill', id: 'chipPill' }, h('span', { text: t('chips') + ': ' }), h('b', { id: 'chipCount', text: num(S.chips) })),
      h('button', { text: t('close'), onclick: () => post('close') })),
    h('div', { class: 'body' }, ...content)))
  root.hidden = false
}
const setChips = n => { S.chips = n; const el = document.getElementById('chipCount'); if (el) el.textContent = num(n) }

/* ---------------------------------------------------------------- cage */
function drawCage() {
  const input = h('input', { type: 'number', min: '1', placeholder: t('amount'), 'aria-label': t('amount') })
  const info = h('div', { class: 'dim' })
  const refreshInfo = () => { info.textContent = `${t('cash')}: $${num(S.cash)}   ${t('bank')}: $${num(S.bank)}   ${t('chips')}: ${num(S.chips)}` }
  refreshInfo()
  const go = async () => {
    const amount = Math.floor(Number(input.value))
    if (!amount || S.busy) return
    S.busy = true
    const r = await post(S.tab === 'buy' ? 'cageBuy' : 'cageCash', { amount })
    S.busy = false
    if (!r.ok) return failed(r)
    S.cash = r.cash
    S.bank = r.bank
    setChips(r.chips)
    refreshInfo()
    input.value = ''
    toast(r.msg || '', true)
  }
  const tabs = h('div', { class: 'row' },
    ['buy', 'cash'].map(k => h('button', { class: S.tab === k ? 'on' : '', text: t(k === 'buy' ? 'buy_chips' : 'cash_out'), onclick: () => { S.tab = k; drawCage() } })))
  const quick = h('div', { class: 'row' },
    [100, 500, 1000, 5000].map(n => h('button', { text: num(n), onclick: () => { input.value = n } })),
    h('button', { text: t('all'), onclick: () => { input.value = S.tab === 'buy' ? Math.min(S.cash, S.max || S.cash) : S.chips } }))
  frame(t('title_cage'), true, info, tabs, input, quick, h('div', { class: 'row' }, h('button', { class: 'primary', text: t('confirm'), onclick: go })))
  input.addEventListener('keydown', e => { if (e.key === 'Enter') go() })
}

/* ---------------------------------------------------------------- slots */
// Shared gradients, referenced by every symbol (one hidden svg in the page).
const defs = svgEl('svg', { width: 0, height: 0, style: 'position:absolute', 'aria-hidden': 'true' }, svgEl('defs', {},
  ...[['gold', '#fde68a', '#d97706'], ['red', '#fdba74', '#b84800'], ['lemon', '#fef9c3', '#eab308'], ['teal', '#ccfbf1', '#0d9488'], ['silver', '#ffffff', '#9ca3af']].map(([id, a, b]) =>
    svgEl('linearGradient', { id: 'g-' + id, x1: 0, y1: 0, x2: 0, y2: 1 }, svgEl('stop', { offset: '0', 'stop-color': a }), svgEl('stop', { offset: '1', 'stop-color': b })))))
document.body.append(defs)
const shape = (tag, attrs) => svgEl(tag, { 'stroke-linejoin': 'round', ...attrs })
const SYMBOL = {
  cherry: () => [shape('path', { d: 'M28 50 Q36 16 62 10 M56 54 Q58 30 62 10', stroke: '#0d9488', 'stroke-width': 4, fill: 'none', 'stroke-linecap': 'round' }),
    shape('circle', { cx: 28, cy: 62, r: 15, fill: 'url(#g-red)', stroke: '#7c2d00', 'stroke-width': 2 }), shape('circle', { cx: 56, cy: 66, r: 15, fill: 'url(#g-red)', stroke: '#7c2d00', 'stroke-width': 2 }),
    shape('circle', { cx: 23, cy: 57, r: 4, fill: '#fff', opacity: '.7' }), shape('circle', { cx: 51, cy: 61, r: 4, fill: '#fff', opacity: '.7' })],
  lemon: () => [shape('path', { d: 'M6 42 Q10 18 42 16 Q74 18 78 42 Q74 66 42 68 Q10 66 6 42 Z', fill: 'url(#g-lemon)', stroke: '#854d0e', 'stroke-width': 2.5 }),
    shape('path', { d: 'M50 16 Q58 4 68 8 Q62 18 50 16 Z', fill: '#2dd4bf', stroke: '#0f766e', 'stroke-width': 2 }), shape('ellipse', { cx: 30, cy: 34, rx: 10, ry: 5, fill: '#fff', opacity: '.55' })],
  bell: () => [shape('path', { d: 'M42 8 C22 8 20 32 16 50 L68 50 C64 32 62 8 42 8 Z', fill: 'url(#g-gold)', stroke: '#92400e', 'stroke-width': 2.5 }),
    shape('rect', { x: 10, y: 50, width: 64, height: 8, rx: 4, fill: 'url(#g-gold)', stroke: '#92400e', 'stroke-width': 2.5 }),
    shape('circle', { cx: 42, cy: 66, r: 7, fill: 'url(#g-gold)', stroke: '#92400e', 'stroke-width': 2 }), shape('path', { d: 'M30 20 Q26 34 25 44', stroke: '#fff', 'stroke-width': 4, fill: 'none', opacity: '.6', 'stroke-linecap': 'round' })],
  bar: () => [shape('rect', { x: 5, y: 22, width: 74, height: 40, rx: 7, fill: 'url(#g-silver)', stroke: '#374151', 'stroke-width': 3 }),
    shape('rect', { x: 10, y: 27, width: 64, height: 30, rx: 4, fill: 'none', stroke: '#374151', 'stroke-width': 1.5 }),
    svgEl('text', { x: 42, y: 51, 'text-anchor': 'middle', 'font-size': 24, 'font-weight': 900, 'letter-spacing': 2, fill: '#111827' }, document.createTextNode('BAR'))],
  seven: () => [svgEl('text', { x: 42, y: 68, 'text-anchor': 'middle', 'font-size': 82, 'font-weight': 900, 'font-family': 'Georgia, serif', fill: 'url(#g-red)', stroke: '#fde68a', 'stroke-width': 3, 'paint-order': 'stroke' }, document.createTextNode('7'))],
  diamond: () => [shape('polygon', { points: '42,6 74,32 42,78 10,32', fill: 'url(#g-teal)', stroke: '#115e59', 'stroke-width': 2.5 }),
    shape('polygon', { points: '10,32 74,32 42,78', fill: '#14b8a6', opacity: '.45' }), shape('polygon', { points: '42,6 56,32 42,78 28,32', fill: '#fff', opacity: '.35' }), shape('path', { d: 'M10 32 H74', stroke: '#115e59', 'stroke-width': 1.5 })],
}
const SYMBOLS = Object.keys(SYMBOL)
const symbolSvg = id => svgEl('svg', { viewBox: '0 0 84 84', role: 'img', 'aria-label': id }, ...(SYMBOL[id] || SYMBOL.cherry)())
const rnd = () => SYMBOLS[Math.floor(Math.random() * SYMBOLS.length)]
const cellOf = id => h('div', { class: 'cell' }, symbolSvg(id))
const reduceMotion = () => window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches

// Win jingle, synthesised with the Web Audio API (no sound files). Needs a click or key first, which a spin always is.
let audioCtx = null
function audio() {
  try {
    audioCtx = audioCtx || new (window.AudioContext || window.webkitAudioContext)()
    if (audioCtx.state === 'suspended') audioCtx.resume()
    return audioCtx
  } catch { return null }
}
function note(ctx, freq, at, dur, vol, type = 'triangle') {
  const osc = ctx.createOscillator(), gain = ctx.createGain()
  osc.type = type
  osc.frequency.value = freq
  gain.gain.setValueAtTime(0.0001, at)
  gain.gain.exponentialRampToValueAtTime(vol, at + 0.01)
  gain.gain.exponentialRampToValueAtTime(0.0001, at + dur)
  osc.connect(gain).connect(ctx.destination)
  osc.start(at)
  osc.stop(at + dur + 0.05)
}
// big = the win is 30 times the bet or more: a longer run with a final chord.
function winSound(big, volume) {
  const ctx = audio()
  if (!ctx) return
  const v = Math.max(0, Math.min(1, volume)) * 0.5
  const t0 = ctx.currentTime + 0.02
  const run = big ? [523, 659, 784, 1047, 784, 1047, 1319, 1568] : [523, 659, 784, 1047]
  run.forEach((f, i) => note(ctx, f, t0 + i * 0.09, 0.22, v))
  const end = t0 + run.length * 0.09
  if (big) [523, 659, 784, 1047].forEach(f => note(ctx, f, end, 0.9, v * 0.6))
  for (let i = 0; i < (big ? 10 : 4); i++) note(ctx, 2200 + (i % 3) * 400, end + 0.05 + i * 0.07, 0.08, v * 0.35, 'sine') // coin sparkle
}

function drawSlots(slot) {
  S.bet = S.bet || slot.bets[0]
  // A reel shows three rows; the middle one is the pay line. Spinning scrolls a looping strip.
  const makeReel = () => {
    const strip = h('div', { class: 'strip' }, [cellOf(rnd()), cellOf('seven'), cellOf(rnd())])
    return { el: h('div', { class: 'reel' }, strip), strip }
  }
  const reels = [makeReel(), makeReel(), makeReel()]
  const startSpin = r => {
    const ids = SYMBOLS.concat(SYMBOLS).concat(SYMBOLS.slice().reverse()).slice(0, SYMBOLS.length * 2)
    r.strip.replaceChildren(...ids.map(cellOf))
    r.strip.className = 'strip spin'
    r.el.classList.add('spinning')
  }
  const stopSpin = (r, id) => {
    r.strip.replaceChildren(cellOf(rnd()), cellOf(id), cellOf(rnd()))
    r.strip.className = 'strip land'
    r.el.classList.remove('spinning')
  }
  const msg = h('div', { class: 'slotmsg', 'aria-live': 'polite' })
  const winLed = h('b', { 'aria-hidden': 'true', text: '0' })
  const betLed = h('b', { text: num(S.bet) })
  const chipLed = h('b', { text: num(slot.chips) })
  const led = (label, el) => h('div', { class: 'led' }, h('span', { text: label }), el)
  const payline = h('div', { class: 'payline', 'aria-hidden': 'true' })
  const spinBtn = h('button', { class: 'spinbtn', text: t('spin') })
  const betBtns = slot.bets.map(b => h('button', { class: 'betchip' + (S.bet === b ? ' on' : ''), text: num(b), 'aria-pressed': String(S.bet === b),
    onclick: () => { if (S.spinning) return; S.bet = b; betLed.textContent = num(b); betBtns.forEach(x => { const on = x.textContent === num(b); x.classList.toggle('on', on); x.setAttribute('aria-pressed', String(on)) }) } }))

  const countUp = (to) => {
    if (reduceMotion() || to <= 0) { winLed.textContent = num(to); return }
    const t0 = performance.now()
    const step = now => {
      const k = Math.min(1, (now - t0) / 700)
      winLed.textContent = num(Math.round(to * k))
      if (k < 1 && document.body.contains(winLed)) requestAnimationFrame(step)
    }
    requestAnimationFrame(step)
  }

  const spin = async () => {
    if (S.spinning) return
    S.spinning = true
    spinBtn.disabled = true
    msg.textContent = ''
    msg.className = 'slotmsg'
    winLed.textContent = '0'
    root.querySelector('.machine')?.classList.remove('won')
    payline.classList.remove('hit')
    if (slot.sound && !S.mute) audio()
    reels.forEach(startSpin)
    const res = await post('slotSpin', { bet: S.bet })
    if (!res.ok) {
      reels.forEach(r => { r.strip.className = 'strip'; r.el.classList.remove('spinning') })
      S.spinning = false
      spinBtn.disabled = false
      return failed(res)
    }
    for (let i = 0; i < 3; i++) {
      await new Promise(r => setTimeout(r, reduceMotion() ? 120 : 520))
      stopSpin(reels[i], res.reels[i])
    }
    await new Promise(r => setTimeout(r, reduceMotion() ? 0 : 280))
    setChips(res.chips)
    chipLed.textContent = num(res.chips)
    const won = res.win > 0
    msg.textContent = won ? t('you_won', num(res.win)) : t('no_win')
    msg.className = won ? 'slotmsg hit' : 'slotmsg'
    if (won) {
      // Not colour alone: the line flashes, a star marks the message and the win counter counts up.
      payline.classList.add('hit')
      root.querySelector('.machine')?.classList.add('won')
      countUp(res.win)
      if (slot.sound && !S.mute) winSound(res.win >= S.bet * 30, slot.volume ?? 0.35)
    }
    S.spinning = false
    spinBtn.disabled = false
  }
  const muteBtn = slot.sound ? h('button', { class: 'mute', 'aria-pressed': String(!!S.mute), text: S.mute ? t('sound_off') : t('sound_on'),
    onclick: () => { S.mute = !S.mute; muteBtn.setAttribute('aria-pressed', String(!!S.mute)); muteBtn.textContent = S.mute ? t('sound_off') : t('sound_on') } }) : null
  spinBtn.onclick = spin
  // Space or Enter spins when no button has the focus.
  S.keyHandler = e => { if ((e.key === ' ' || e.key === 'Enter') && e.target === document.body) { e.preventDefault(); spin() } }
  document.addEventListener('keydown', S.keyHandler)

  const payRow = (id, pay, label) => h('div', { class: 'payrow' }, h('span', { class: 'psym' }, symbolSvg(id)), h('span', { class: 'pdesc', text: label || '' }), h('b', { text: 'x' + num(pay) }))
  const paytable = h('div', { class: 'paytable' }, h('h2', { text: t('paytable') }), h('div', { class: 'dim', text: t('pay_three') }),
    ...(slot.pays || []).slice().sort((a, b) => b.pay - a.pay).map(p => payRow(p.id, p.pay)),
    slot.two ? payRow('cherry', slot.two, t('pay_two_cherries')) : null)

  setChips(slot.chips)
  frame(t('slots_title'), 'slotwin',
    h('div', { class: 'slotlayout' },
      h('div', { class: 'machine' },
        h('div', { class: 'marquee', 'aria-hidden': 'true' }, Array.from({ length: 14 }, (_, i) => h('i', { style: `animation-delay:${(i % 2) * 0.5}s` }))),
        h('div', { class: 'window' }, h('div', { class: 'reels' }, reels.map(r => r.el)), payline, h('div', { class: 'gloss', 'aria-hidden': 'true' })),
        msg,
        h('div', { class: 'leds' }, led(t('chips'), chipLed), led(t('bet_label'), betLed), led(t('win_label'), winLed)),
        h('div', { class: 'betrow' }, h('span', { class: 'dim', text: t('bet_label') }), betBtns),
        h('div', { class: 'row', style: 'justify-content:center' }, spinBtn, muteBtn)),
      paytable))
}

/* ---------------------------------------------------------------- tables */
const REDS = new Set([1, 3, 5, 7, 9, 12, 14, 16, 18, 19, 21, 23, 25, 27, 30, 32, 34, 36])
const SUITS = { S: '\u2660', H: '\u2665', D: '\u2666', C: '\u2663' }

function cardEl(text) {
  if (text === '??') return h('div', { class: 'card back', text: '?' })
  const suit = text.slice(-1), rank = text.slice(0, -1)
  return h('div', { class: 'card' + (suit === 'H' || suit === 'D' ? ' redsuit' : ''), 'aria-label': rank + ' ' + suit },
    h('span', { text: rank }), h('span', { class: 'suit', text: SUITS[suit] }))
}

function phaseText(v) {
  if (v.phase === 'bet') return t('ph_bet')
  if (v.phase === 'play') return v.turn === v.you ? t('ph_your_turn') : t('ph_turn', (v.seats.find(s => s.src === v.turn) || {}).name || '')
  if (v.phase === 'decide') return t('ph_decide')
  if (v.phase === 'deal') return t('ph_deal')
  if (v.phase === 'dealer' || v.phase === 'show') return t('ph_dealer')
  if (v.phase === 'spin') return t('ph_spin')
  if (v.phase === 'result') return t('ph_result')
  return t('ph_idle')
}

const resultText = r => ({ win: t('r_win'), lose: t('r_lose'), push: t('r_push'), blackjack: t('r_blackjack'), bust: t('r_bust'), fold: t('r_fold') }[r] || '')

function startCount(el, secs) {
  stopTimer()
  S.left = Math.ceil(secs)
  el.textContent = S.left > 0 ? S.left : ''
  S.timer = setInterval(() => { S.left = Math.max(0, S.left - 1); el.textContent = S.left > 0 ? S.left : '' }, 1000)
}

async function act(name, data) {
  if (S.busy) return
  S.busy = true
  const r = await post(name, data)
  S.busy = false
  if (!r.ok) failed(r)
  return r
}

function betControls(v) {
  const input = h('input', { type: 'number', min: v.min, max: v.max, value: S.chipAmount || v.min, 'aria-label': t('amount') })
  const mine = v.seats.find(s => s.src === v.you)
  const quick = [v.min, v.min * 5, v.min * 10, v.max].filter((n, i, a) => n <= v.max && a.indexOf(n) === i)
  return h('div', { class: 'controls' },
    quick.map(n => h('button', { text: num(n), onclick: () => { input.value = n } })),
    input,
    h('button', { class: 'primary', text: t('place_bet'), onclick: () => { S.chipAmount = Math.floor(Number(input.value)); act('bet', { key: 'main', amount: S.chipAmount }) } }),
    mine && mine.bet > 0 ? h('button', { text: t('clear_bets'), onclick: () => act('clear') }) : null)
}

function seatEl(s, v) {
  const res = s.result ? h('div', { class: 'res ' + (s.result === 'win' || s.result === 'blackjack' ? 'good' : s.result === 'push' ? '' : 'badres'), text: resultText(s.result) + (s.won ? ` (${s.won > 0 ? '+' : ''}${num(s.won)})` : '') }) : h('div', { class: 'res' })
  const extra = s.hand ? h('div', { class: 'dim', text: t(s.hand) }) : null
  return h('div', { class: 'seat' + (s.src === v.you ? ' you' : '') + (v.turn === s.src ? ' turn' : '') },
    h('div', { class: 'name', text: s.name }),
    h('div', { class: 'bet', text: s.bet > 0 ? `${t('bet_label')}: ${num(s.bet)}` : '' }),
    s.cards ? h('div', { class: 'cards' }, s.cards.map(cardEl)) : null,
    s.total ? h('div', { class: 'dim', text: `${t('total')}: ${s.total}` }) : null,
    extra,
    s.status === 'blackjack' ? h('div', { text: t('r_blackjack') }) : s.status === 'bust' ? h('div', { text: t('r_bust') }) : null,
    s.play ? h('div', { text: t('play') }) : null,
    res)
}

function rouletteBoard(v) {
  const place = key => act('bet', { key, amount: S.chipAmount || v.min })
  const mine = v.seats.find(s => s.src === v.you) || {}
  const bets = mine.bets || {}
  const cell = (key, label, cls) => h('div', { class: 'cell ' + (cls || ''), role: 'button', tabindex: 0, 'aria-label': label, onclick: () => place(key), onkeydown: e => { if (e.key === 'Enter') place(key) } },
    h('span', { text: label }), bets[key] ? h('span', { class: 'chipmark', text: bets[key] }) : null)
  const board = h('div', { class: 'board' })
  const zero = cell('n:0', '0', 'zero')
  board.append(zero)
  // three rows: 3,6,...36 / 2,5,...35 / 1,4,...34, then the column bets
  for (let row = 0; row < 3; row++) {
    for (let col = 0; col < 12; col++) {
      const n = (3 - row) + col * 3
      board.append(cell('n:' + n, String(n), REDS.has(n) ? 'red' : ''))
    }
    board.append(cell('c' + (3 - row), '2:1', 'outside'))
  }
  const doz = h('div', { class: 'doz-row' }, [['d1', '1-12'], ['d2', '13-24'], ['d3', '25-36']].map(([k, l]) => cell(k, l, 'outside')))
  const out = h('div', { class: 'outside-row' },
    cell('low', '1-18', 'outside'), cell('even', t('even'), 'outside'), cell('red', t('red'), 'outside red'),
    cell('black', t('black'), 'outside'), cell('odd', t('odd'), 'outside'), cell('high', '19-36', 'outside'))
  return h('div', {}, board, doz, out)
}

function drawTable(v, first) {
  S.table = v
  setChips(v.chips)
  const gameName = t('g_' + v.game)
  const countEl = h('div', { class: 'count', 'aria-live': 'off' })
  const felt = h('div', { class: 'felt' })
  felt.append(h('div', { class: 'status' }, h('div', { class: 'grow', text: phaseText(v) }), h('span', { class: 'dim', text: t('min_max', num(v.min), num(v.max)) }), countEl))

  if (v.dealer) {
    felt.append(h('div', { class: 'dealer' },
      h('div', { class: 'label', text: t('dealer') + (v.dealer.total ? ` (${v.dealer.total})` : '') + (v.dealer.hand ? ` - ${t(v.dealer.hand)}` : '') }),
      h('div', { class: 'cards' }, v.dealer.cards.map(cardEl)),
      v.dealer.qualifies === undefined ? null : h('div', { class: 'dim', text: t(v.dealer.qualifies ? 'dealer_qualifies' : 'dealer_not_qualify') })))
  }
  if (v.game === 'roulette') {
    const wheel = h('div', { class: 'wheel', 'aria-live': 'polite' })
    if (v.phase === 'spin' || v.phase === 'result') {
      if (v.phase === 'spin') {
        const anim = setInterval(() => { wheel.textContent = Math.floor(Math.random() * 37) }, 80)
        setTimeout(() => { clearInterval(anim); wheel.textContent = v.result }, Math.max(500, v.remaining * 1000 - 600))
      } else wheel.textContent = v.result
    }
    felt.append(wheel)
    felt.append(h('div', { class: 'hist' }, h('span', { class: 'dim', style: 'background:none', text: t('last_numbers') }),
      (v.history || []).map(n => h('span', { class: n === 0 ? 'zero' : REDS.has(n) ? 'red' : '', text: String(n) }))))
    if (v.phase === 'bet') {
      const amounts = [v.min, v.min * 5, v.min * 20, v.min * 100].filter(n => n <= v.max)
      if (!S.chipAmount || !amounts.includes(S.chipAmount)) S.chipAmount = amounts[0]
      felt.append(h('div', { class: 'controls' }, h('span', { class: 'dim', text: t('chip_value') }),
        amounts.map(n => h('button', { class: S.chipAmount === n ? 'on' : '', text: num(n), onclick: e => { S.chipAmount = n; e.target.parentNode.querySelectorAll('button').forEach(b => b.classList.toggle('on', b === e.target)) } })),
        h('button', { text: t('clear_bets'), onclick: () => act('clear') })))
      felt.append(rouletteBoard(v))
    }
  }
  felt.append(h('div', { class: 'seats' }, v.seats.map(s => seatEl(s, v))))

  const mine = v.seats.find(s => s.src === v.you)
  if (v.phase === 'bet' && v.game !== 'roulette') felt.append(betControls(v))
  if (v.game === 'blackjack' && v.phase === 'play' && v.turn === v.you && mine && !mine.status) {
    felt.append(h('div', { class: 'controls' },
      h('button', { class: 'ok', text: t('hit'), onclick: () => act('act', { action: 'hit' }) }),
      h('button', { text: t('stand'), onclick: () => act('act', { action: 'stand' }) }),
      mine.cards && mine.cards.length === 2 ? h('button', { text: t('double'), onclick: () => act('act', { action: 'double' }) }) : null))
  }
  felt.append(h('div', { class: 'controls' }, h('button', { text: t('leave_table'), onclick: () => post('close') })))

  frame(`${v.label} - ${gameName}`, false, felt)
  startCount(countEl, v.remaining)
}

/* ---------------------------------------------------------------- seated bar (three card poker: no window, no mouse) */
const bar = document.getElementById('bar')
const rlres = document.getElementById('rlres')
const RL_RED = new Set([1, 3, 5, 7, 9, 12, 14, 16, 18, 19, 21, 23, 25, 27, 30, 32, 34, 36])
const rlKind = n => (n === 0 ? 'zero' : RL_RED.has(n) ? 'red' : 'black')

/* roulette: the number the ball landed on and what it meant for you (the colour is always spelled out, never colour alone) */
function drawRlResult(v, mine) {
  if (v.game !== 'roulette' || v.phase !== 'result' || v.result == null) { rlres.hidden = true; return }
  const kind = rlKind(v.result)
  let line, cls
  if (!mine.result) { line = t('rl_nobet'); cls = '' }
  else if (mine.result === 'win') { line = '\u2713 ' + t('rl_won', num(Math.max(0, mine.won || 0))); cls = 'good' }
  else { line = '\u2717 ' + t('rl_lost', num(Math.abs(mine.won || 0))); cls = 'badres' }
  rlres.replaceChildren(
    h('div', { class: 'rlnum ' + kind, text: String(v.result) }),
    h('div', { class: 'rlkind', text: kind === 'zero' ? t('rl_zero') : t(kind) }),
    h('div', { class: 'rlline ' + cls, text: line }),
    h('div', { class: 'hist' }, (v.history || []).slice(0, 12).map(n => h('span', { class: rlKind(n) === 'black' ? '' : rlKind(n), text: String(n) }))))
  rlres.hidden = false
}

function drawBar(d) {
  if (d.labels) S.labels = d.labels
  const v = d.table
  const mine = v.seats.find(s => s.src === v.you) || {}
  const countEl = h('b', { class: 'count' })
  const key = (cap, text) => h('span', { class: 'hint' }, h('kbd', { text: cap }), h('span', { text }))
  const hints = []
  const bj = v.game === 'blackjack'
  const rl = v.game === 'roulette'
  if (v.phase === 'bet' && rl) {
    if (d.cam) hints.push(key('Mouse', t('key_rl_mouse')), key('Right click', t('key_rl_remove')))
    hints.push(key('\u25C0 \u25B6 \u25B2 \u25BC', t('key_rl_move')), key('E / X', t('key_rl_amount')), key('Enter', t('key_rl_bet', num(d.amount))), key('Z', t('key_rl_view')))
    if (mine.bet > 0) hints.push(key('Q', t('key_clear')))
  } else if (v.phase === 'bet') {
    hints.push(key('\u25C0 \u25B6', t(bj ? 'key_bj_amount' : 'key_amount')), key('Enter', t(bj ? 'key_bj_bet' : 'key_bet')))
    if (mine.bet > 0) hints.push(key('Q', t('key_clear')))
  }
  if (bj && v.phase === 'play' && v.turn === v.you) {
    hints.push(key('E', t('hit')), key('X', t('stand')))
    if (mine.cards && mine.cards.length === 2) hints.push(key('Z', t('double')))
  }
  if (v.phase === 'decide' && mine.bet > 0 && !mine.decided) hints.push(key('E', t('key_play')), key('X', t('key_fold')))
  hints.push(key('Backspace', t('key_leave')))
  const res = mine.result ? h('b', { class: 'res ' + (mine.result === 'win' ? 'good' : mine.result === 'push' ? '' : 'badres'), text: resultText(mine.result) + (mine.won ? ` (${mine.won > 0 ? '+' : ''}${num(mine.won)})` : '') }) : null
  bar.className = rl && d.cam ? 'side' : ''
  bar.replaceChildren(
    h('div', { class: 'barrow' }, h('b', { text: v.label }), h('span', { text: phaseText(v) }), countEl),
    h('div', { class: 'barrow' },
      h('span', { text: `${t('chips')}: ${num(v.chips)}` }),
      h('span', { text: `${t('bet_label')}: ${num(mine.bet || 0)}` }),
      v.phase === 'bet' ? h('b', { class: 'sel', text: `${t('amount')}: ${num(d.amount)}` }) : null,
      rl && v.phase === 'bet' && d.target ? h('b', { class: 'sel', text: `${t('rl_target')}: ${d.target}` }) : null,
      mine.hand ? h('span', { text: t(mine.hand) }) : null,
      bj && mine.total && v.phase !== 'bet' && v.phase !== 'deal' ? h('span', { text: `${t('total')}: ${mine.total}` }) : null,
      res),
    h('div', { class: 'barrow hints' }, hints))
  drawRlResult(v, mine)
  bar.hidden = false
  startCount(countEl, v.remaining)
}

/* ---------------------------------------------------------------- messages */
window.addEventListener('message', e => {
  const d = e.data || {}
  if (d.action === 'open') {
    S.labels = d.labels || {}
    S.mode = d.mode
    S.spinning = false
    S.busy = false
    S.bet = null
    if (d.mode === 'cage') { S.cash = d.cage.cash; S.bank = d.cage.bank; S.chips = d.cage.chips; S.max = d.cage.max; S.tab = 'buy'; drawCage() }
    else if (d.mode === 'slots') drawSlots(d.slot)
    else if (d.mode === 'table') drawTable(d.table, true)
  } else if (d.action === 'aim') aim.hidden = !d.on
  else if (d.action === 'bar') drawBar(d)
  else if (d.action === 'table' && S.mode === 'table') drawTable(d.table)
  else if (d.action === 'wheel') showWheel(d)
  else if (d.action === 'hide') { aim.hidden = true; rlres.hidden = true; stopTimer(); root.hidden = true; root.replaceChildren(); bar.hidden = true; bar.replaceChildren(); S.mode = null }
})

document.addEventListener('keydown', e => { if (e.key === 'Escape' && !root.hidden) post('close') })

/* the layout camera of roulette: this page has the focus (the game's keys keep working) and reports the mouse */
const aim = document.getElementById('aim')
let aimPending = null
aim.addEventListener('mousemove', e => {
  const first = aimPending === null
  aimPending = { x: e.clientX / window.innerWidth, y: e.clientY / window.innerHeight }
  if (first) requestAnimationFrame(() => { const p = aimPending; aimPending = null; post('aim', p) })
})
aim.addEventListener('mousedown', e => { if (e.button === 0) post('aimClick') })
aim.addEventListener('contextmenu', e => { e.preventDefault(); post('aimRemove') })
aim.addEventListener('wheel', e => { e.preventDefault(); post('aimWheel', { dir: e.deltaY }) }, { passive: false })

/* Lucky Wheel prize */
const whres = document.getElementById('whres')
let whTimer = null
function showWheel(d) {
  if (d.labels) S.labels = d.labels
  const text = d.kind === 'car' ? t('wheel_won_car', d.item || '') : d.kind === 'cash' ? t('wheel_won_cash', num(d.amount)) : d.kind === 'item' ? t('wheel_won_item', num(d.amount), d.item || '') : t('wheel_won_chips', num(d.amount))
  whres.replaceChildren(h('div', { class: 'whtitle', text: t('wheel_title') }), h('div', { class: 'whline', text: '\u2713 ' + text }))
  whres.hidden = false
  clearTimeout(whTimer)
  whTimer = setTimeout(() => { whres.hidden = true }, 7000)
}
