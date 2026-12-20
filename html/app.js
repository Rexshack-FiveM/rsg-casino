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
  root.replaceChildren(h('div', { class: 'win' + (small ? ' small' : ''), role: 'dialog', 'aria-label': title },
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
const SYMBOL = {
  cherry: () => [svgEl('circle', { cx: 28, cy: 62, r: 14, fill: '#fb923c' }), svgEl('circle', { cx: 56, cy: 66, r: 14, fill: '#fb923c' }), svgEl('path', { d: 'M28 48 Q40 14 62 10 M56 52 Q58 30 62 10', stroke: '#2dd4bf', 'stroke-width': 4, fill: 'none' })],
  lemon: () => [svgEl('ellipse', { cx: 42, cy: 44, rx: 30, ry: 20, fill: '#fde047' }), svgEl('path', { d: 'M12 44 L4 40 M72 44 L80 40', stroke: '#fde047', 'stroke-width': 5 })],
  bell: () => [svgEl('path', { d: 'M42 8 C20 8 18 34 14 52 L70 52 C66 34 64 8 42 8 Z', fill: '#fbbf24' }), svgEl('circle', { cx: 42, cy: 62, r: 8, fill: '#fbbf24' })],
  bar: () => [svgEl('rect', { x: 6, y: 24, width: 72, height: 38, rx: 6, fill: '#e5e7eb' }), svgEl('text', { x: 42, y: 52, 'text-anchor': 'middle', 'font-size': 26, 'font-weight': 800, fill: '#111827' }, document.createTextNode('BAR'))],
  seven: () => [svgEl('text', { x: 42, y: 66, 'text-anchor': 'middle', 'font-size': 76, 'font-weight': 900, fill: '#fb923c' }, document.createTextNode('7'))],
  diamond: () => [svgEl('polygon', { points: '42,6 76,36 42,78 8,36', fill: '#2dd4bf' }), svgEl('polygon', { points: '42,6 56,36 42,78 28,36', fill: '#99f6e4' })],
}
const SYMBOLS = Object.keys(SYMBOL)
const symbolSvg = id => svgEl('svg', { viewBox: '0 0 84 84', role: 'img', 'aria-label': id }, ...(SYMBOL[id] || SYMBOL.cherry)())

function drawSlots(slot) {
  S.bet = S.bet || slot.bets[0]
  const reels = [0, 1, 2].map(() => h('div', { class: 'reel' }, symbolSvg('seven')))
  const msg = h('div', { class: 'slotmsg', 'aria-live': 'polite' })
  const spinBtn = h('button', { class: 'primary', text: t('spin') })
  const betBtns = slot.bets.map(b => h('button', { class: S.bet === b ? 'on' : '', text: num(b), onclick: () => { if (S.spinning) return; S.bet = b; betBtns.forEach(x => x.classList.toggle('on', x.textContent === num(b))) } }))
  spinBtn.onclick = async () => {
    if (S.spinning) return
    S.spinning = true
    spinBtn.disabled = true
    msg.textContent = ''
    msg.className = 'slotmsg'
    reels.forEach(r => r.classList.add('spin'))
    const anim = setInterval(() => reels.forEach(r => { if (r.classList.contains('spin')) r.replaceChildren(symbolSvg(SYMBOLS[Math.floor(Math.random() * SYMBOLS.length)])) }), 90)
    const res = await post('slotSpin', { bet: S.bet })
    if (!res.ok) {
      clearInterval(anim)
      reels.forEach(r => r.classList.remove('spin'))
      S.spinning = false
      spinBtn.disabled = false
      return failed(res)
    }
    for (let i = 0; i < 3; i++) {
      await new Promise(r => setTimeout(r, 450))
      reels[i].classList.remove('spin')
      reels[i].replaceChildren(symbolSvg(res.reels[i]))
    }
    clearInterval(anim)
    setChips(res.chips)
    msg.textContent = res.win > 0 ? t('you_won', num(res.win)) : t('no_win')
    msg.className = res.win > 0 ? 'slotmsg win' : 'slotmsg'
    S.spinning = false
    spinBtn.disabled = false
  }
  setChips(slot.chips)
  frame(t('slots_title'), true,
    h('div', { class: 'reels' }, reels), msg,
    h('div', { class: 'row', style: 'justify-content:center' }, h('span', { class: 'dim', text: t('bet_label') }), betBtns),
    h('div', { class: 'row', style: 'justify-content:center' }, spinBtn))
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
  if (v.game === 'threecard' && v.phase === 'decide' && mine && mine.bet > 0 && !mine.decided) {
    felt.append(h('div', { class: 'controls' },
      h('button', { class: 'ok', text: '\u2713 ' + t('play'), onclick: () => act('act', { action: 'play' }) }),
      h('button', { class: 'bad', text: '\u2715 ' + t('fold'), onclick: () => act('act', { action: 'fold' }) })))
  }
  felt.append(h('div', { class: 'controls' }, h('button', { text: t('leave_table'), onclick: () => post('close') })))

  frame(`${v.label} - ${gameName}`, false, felt)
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
  } else if (d.action === 'table' && S.mode === 'table') drawTable(d.table)
  else if (d.action === 'hide') { stopTimer(); root.hidden = true; root.replaceChildren(); S.mode = null }
})

document.addEventListener('keydown', e => { if (e.key === 'Escape' && !root.hidden) post('close') })
