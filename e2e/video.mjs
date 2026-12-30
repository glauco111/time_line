// Grava uma partida real com dois celulares, para o vídeo de divulgação.
import { chromium } from 'playwright';
import fs from 'node:fs';

const URL = 'https://quemveioprimeiro.com.br/';
const OUT = 'resultado';
fs.mkdirSync(OUT, { recursive: true });
const years = new Map([...fs.readFileSync('lib/cards.dart', 'utf8')
  .matchAll(/text: '((?:[^'\\]|\\.)*)', year: (-?\d+)/g)]
  .map((m) => [m[1].replace(/\\'/g, "'"), Number(m[2])]));

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

const nodes = (p) => p.evaluate(() => [...document.querySelectorAll('flt-semantics, input, textarea')]
  .map((e) => {
    const label = e.getAttribute('aria-label') || [...e.childNodes]
      .filter((n) => n.nodeType === 3 || n.tagName === 'SPAN').map((n) => n.textContent).join('');
    const r = e.getBoundingClientRect();
    return { label, tag: e.tagName, x: r.x + r.width / 2, y: r.y + r.height / 2, h: r.height, area: r.width * r.height };
  }).filter((n) => n.label && n.area > 0));
const allText = async (p) => (await nodes(p)).map((n) => n.label).join(' | ');

async function waitFor(p, test, what, ms = 30000) {
  const end = Date.now() + ms;
  for (;;) {
    const found = (await nodes(p)).filter((n) => test(n)).sort((a, b) => a.area - b.area)[0];
    if (found) return found;
    if (Date.now() > end) throw new Error(`${p.nick}: não achei ${what}. Tela: ${await allText(p)}`);
    await sleep(250);
  }
}
const has = (s) => (n) => n.label.includes(s);
const click = async (p, s) => { const n = await waitFor(p, has(s), s); await p.mouse.click(n.x, n.y); };
// Fatos na tela, de cima para baixo.
async function order(p) {
  const all = await nodes(p);
  const found = [];
  for (const text of years.keys()) {
    const n = all.filter((n) => n.label.includes(text)).sort((a, b) => a.area - b.area)[0];
    if (n) found.push({ ...n, text });
  }
  // "Copa do Mundo no Brasil" também aparece dentro de "Primeira Copa...".
  return found
    .filter((f) => !found.some((g) => g !== f && g.y === f.y && g.text.includes(f.text)))
    .sort((a, b) => a.y - b.y);
}

async function arrange(p, wanted) {
  for (let tries = 0; tries < 15; tries++) {
    const now = await order(p);
    const i = wanted.findIndex((t, i) => now[i]?.text !== t);
    if (i < 0) return true;
    const from = now.find((n) => n.text === wanted[i]);
    await p.mouse.move(from.x, from.y);
    await p.mouse.down();
    await sleep(100);
    await p.mouse.move(from.x, now[i].y - now[i].h * 0.2, { steps: 35 });
    await sleep(300);
    await p.mouse.up();
    await sleep(600);
  }
  return false;
}

// Bolinha que mostra onde o dedo está tocando.
const finger = () => {
  const add = () => {
    const dot = document.createElement('div');
    dot.style.cssText = 'position:fixed;left:-99px;top:-99px;width:34px;height:34px;margin:-17px;' +
      'border-radius:50%;background:rgba(255,255,255,.55);border:3px solid rgba(0,0,0,.35);' +
      'pointer-events:none;z-index:2147483647;transition:transform .12s';
    document.documentElement.appendChild(dot);
    const move = (e) => { dot.style.left = e.clientX + 'px'; dot.style.top = e.clientY + 'px'; };
    addEventListener('pointermove', move, true);
    addEventListener('pointerdown', (e) => { move(e); dot.style.transform = 'scale(.7)'; }, true);
    addEventListener('pointerup', () => { dot.style.transform = 'scale(1)'; }, true);
  };
  if (document.readyState === 'loading') addEventListener('DOMContentLoaded', add);
  else add();
};

const marks = {};
const mark = (name) => { marks[name] = Date.now(); console.log(name); };
const size = { width: 390, height: 760 };
const browser = await chromium.launch({ args: ['--disable-background-timer-throttling', '--disable-renderer-backgrounding', '--disable-backgrounding-occluded-windows'] });
const players = [];
for (const nick of ['Ana', 'Bruno']) {
  const context = await browser.newContext({ viewport: size, locale: 'pt-BR', recordVideo: { dir: OUT, size } });
  // Gravações não contam como visita.
  await context.route(/cloudflareinsights/, (route) => route.abort());
  await context.addInitScript(finger);
  const p = await context.newPage();
  p.born = Date.now();
  p.nick = nick;
  p.context_ = context;
  players.push(p);
}
for (const p of players) {
  await p.goto(URL);
  await p.waitForSelector('flt-semantics-placeholder', { state: 'attached', timeout: 60000 });
  await p.evaluate(() => document.querySelector('flt-semantics-placeholder').click());
  await waitFor(p, has('Criar sala'), 'tela inicial');
}
const [host, guest] = players;

async function type(p, label, value) {
  const input = p.locator(`input[aria-label*="${label}"]`);
  await waitFor(p, (n) => n.tag === 'INPUT' && n.label.includes(label), label);
  await input.focus();
  await sleep(500);
  await p.keyboard.type(value, { delay: 140 });
  await sleep(500);
}
const tap = async (p, s) => {
  const n = await waitFor(p, has(s), s);
  await p.mouse.move(n.x, n.y, { steps: 15 });
  await sleep(250);
  await p.mouse.down();
  await sleep(150);
  await p.mouse.up();
};

await sleep(2000);
mark('criar');
await type(host, 'apelido', host.nick);
await tap(host, 'Criar sala');
await waitFor(host, has('Estou pronto'), 'sala de espera');
const m = (await allText(host)).match(/Código da sala[\s|]*((?:[A-Z0-9][\s|]*){5})/);
const code = m[1].replace(/[\s|]/g, '');
await sleep(1500);
mark('entrar');
await type(guest, 'apelido', guest.nick);
await type(guest, 'Código', code);
await tap(guest, 'Entrar na sala');
await waitFor(guest, has('Estou pronto'), 'sala de espera');
await sleep(1500);
mark('prontos');
await tap(host, 'Estou pronto');
await sleep(800);
await tap(guest, 'Estou pronto');
for (const p of players) await waitFor(p, has('Confirmar'), 'rodada');
mark('ordenar');
await sleep(2500);
const board = (await order(host)).map((f) => f.text);
const right = [...board].sort((a, b) => years.get(a) - years.get(b));
// O convidado erra duas posições, para o resultado mostrar verde e vermelho.
const almost = [right[0], right[2], right[1], right[3], right[4], right[5]];
await Promise.all([arrange(host, right), arrange(guest, almost)]);
await sleep(1000);
await tap(host, 'Confirmar');
await sleep(1500);
await tap(guest, 'Confirmar');
for (const p of players) await waitFor(p, has('ponto(s)'), 'resultado');
mark('resultado');
await sleep(4000);
mark('minhas');
await tap(guest, 'Minhas Respostas');
await sleep(3500);
mark('placar');
for (const p of players) {
  await p.mouse.move(size.width / 2, size.height / 2);
  for (let i = 0; i < 12; i++) { await p.mouse.wheel(0, 40); await sleep(60); }
}
await sleep(3500);
mark('fim');

const names = ['anfitriao', 'convidado'];
const born = {};
for (const [i, p] of players.entries()) {
  born[names[i]] = p.born;
  const video = p.video();
  await p.context_.close();
  await video.saveAs(`${OUT}/${names[i]}.webm`);
  await video.delete();
}
fs.writeFileSync(`${OUT}/tempos.json`, JSON.stringify({ born, marks }, null, 2));
await browser.close();
