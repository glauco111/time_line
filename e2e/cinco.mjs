// Partida completa com 5 jogadores no site publicado.
import { chromium } from 'playwright';
import fs from 'node:fs';

const URL = 'https://glauco111.github.io/time_line/';
const OUT = 'resultado';
fs.mkdirSync(OUT, { recursive: true });
const years = new Map([...fs.readFileSync('lib/cards.dart', 'utf8')
  .matchAll(/text: '((?:[^'\\]|\\.)*)', year: (-?\d+)/g)]
  .map((m) => [m[1].replace(/\\'/g, "'"), Number(m[2])]));

const log = [];
const say = (t) => { console.log(t); log.push(t); };
let failed = 0;
const check = (ok, t) => { if (!ok) failed++; say(`${ok ? 'OK   ' : 'FALHA'} ${t}`); };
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
async function type(p, label, value) {
  const input = p.locator(`input[aria-label*="${label}"]`);
  const focus = {
    foco: async () => { await input.focus(); },
    toque: async (n) => { await p.mouse.click(n.x, n.y, { delay: 150 }); },
    elemento: async () => { await input.click({ force: true, delay: 150 }); },
    preencher: async () => { await input.fill(value); },
    teclado: async () => { await p.mouse.click(5, 5); await p.keyboard.press('Tab'); await p.keyboard.press('Tab'); },
  };
  for (const [how, go] of Object.entries(focus)) {
    const n = await waitFor(p, (n) => n.tag === 'INPUT' && n.label.includes(label), label);
    await go(n);
    await sleep(800);
    if (how !== 'preencher') {
      await p.keyboard.press('Control+A');
      await p.keyboard.type(value, { delay: 80 });
      await sleep(800);
    }
    const got = await input.inputValue();
    if (got.toLowerCase() === value.toLowerCase()) return;
    const active = await p.evaluate(() => {
      let e = document.activeElement;
      while (e?.shadowRoot?.activeElement) e = e.shadowRoot.activeElement;
      return e?.outerHTML.slice(0, 300);
    });
    say(`     (${p.nick}: ${how} não digitou em ${label}; valor "${got}", foco em ${active})`);
  }
  say(`     html: ${await input.evaluate((e) => e.parentElement.outerHTML.slice(0, 500))}`);
  throw new Error(`${p.nick}: não consegui digitar em ${label}`);
}
const shot = (p, name) => p.screenshot({ path: `${OUT}/${name}.png` });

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
    await p.mouse.move(from.x, now[i].y - now[i].h * 0.2, { steps: 20 });
    await sleep(300);
    await p.mouse.up();
    await sleep(600);
  }
  return false;
}

const browser = await chromium.launch({ args: ['--disable-background-timer-throttling', '--disable-renderer-backgrounding', '--disable-backgrounding-occluded-windows'] });
const names = ['Ana', 'Bruno', 'Carla', 'Diego', 'Elisa'];
const players = [];
const traffic = [];
const started = Date.now();
try {
  for (const nick of names) {
    const context = await browser.newContext({ viewport: { width: 420, height: 1200 }, locale: 'pt-BR' });
    const p = await context.newPage();
    p.nick = nick;
    // Registro do que cada navegador manda e recebe pelo servidor.
    p.on('websocket', (ws) => {
      const note = (dir) => ({ payload }) => {
        const text = Buffer.from(payload).toString('utf8');
        for (const m of text.matchAll(/"type":"(\w+)"/g)) {
          const ready = m[1] === 'ready_state' ? ` ${(text.match(/"ready":true/g) || []).length}` : '';
          traffic.push(`${((Date.now() - started) / 1000).toFixed(1)}s ${nick} ${dir} ${m[1]}${ready}`);
        }
      };
      ws.on('framesent', note('enviou'));
      ws.on('framereceived', note('recebeu'));
      ws.on('close', () => traffic.push(`${((Date.now() - started) / 1000).toFixed(1)}s ${nick} conexão fechada`));
    });
    p.on('pageerror', (e) => check(false, `erro de página (${nick}): ${e.message}`));
    await p.goto(URL);
    await p.waitForSelector('flt-semantics-placeholder', { state: 'attached', timeout: 60000 });
    await p.evaluate(() => document.querySelector('flt-semantics-placeholder').click());
    await waitFor(p, has('Criar sala'), 'tela inicial');
    players.push(p);
  }
  const [host, ...guests] = players;
  await shot(host, '01-inicio');

  await type(host, 'apelido', host.nick);
  const rounds = await waitFor(host, has('Rodadas:'), 'rodadas');
  // O controle fica logo abaixo do texto: clicar na ponta esquerda escolhe 3.
  await host.mouse.click(45, rounds.y + 30);
  await sleep(500);
  check((await allText(host)).includes('Rodadas: 3'), 'anfitrião escolheu 3 rodadas');
  await click(host, 'Criar sala');
  await waitFor(host, has('Estou pronto'), 'sala de espera');
  const m = (await allText(host)).match(/Código da sala[\s|]*((?:[A-Z0-9][\s|]*){5})/);
  if (!m) throw new Error('código não encontrado: ' + await allText(host));
  const code = m[1].replace(/[\s|]/g, '');
  say(`     sala ${code}`);

  const join = async (p, nick) => {
    await type(p, 'apelido', nick);
    await type(p, 'Código', code);
    await click(p, 'Entrar na sala');
  };
  await join(guests[0], 'ana');
  await waitFor(guests[0], has('Já tem um'), 'aviso de apelido repetido');
  check(true, 'apelido repetido recusado na própria tela inicial');
  await shot(guests[0], '02-apelido-repetido');
  for (const p of guests) {
    await join(p, p.nick);
    await waitFor(p, has('Estou pronto'), 'sala de espera');
  }
  await sleep(2000);
  const lobby = await allText(host);
  check(names.every((n) => lobby.includes(n)), '5 jogadores na sala');
  await shot(host, '03-sala');

  const totals = Object.fromEntries(names.map((n) => [n, 0]));
  for (let round = 1; round <= 3; round++) {
    if (round === 1) for (const p of players) await click(p, 'Estou pronto');
    else for (const p of players) await click(p, 'Pronto para a próxima');
    for (const p of players) await waitFor(p, has('Confirmar'), `rodada ${round}`);
    await sleep(1000);
    const boards = [];
    for (const p of players) boards.push((await order(p)).map((f) => f.text));
    check(boards.every((b) => b.length === 6 && b.join() === boards[0].join()), `rodada ${round}: mesma carta com 6 fatos para os 5`);
    const right = [...boards[0]].sort((a, b) => years.get(a) - years.get(b));
    // Ana e Bruno acertam tudo (Bruno demora mais), Carla troca os dois primeiros,
    // Diego confirma sem mexer, Elisa inverte (na rodada 1 deixa o tempo acabar).
    if (round === 1) {
      // Confere telas pequenas de celular no site de verdade.
      const small = players[4];
      for (const [width, height] of [[375, 550], [320, 480]]) {
        await small.setViewportSize({ width, height });
        await sleep(1500);
        const cards = await order(small);
        const visible = cards.filter((c) => c.y + c.h / 2 <= height);
        check(visible.length === 6, `tela ${width}x${height}: ${visible.length} de 6 fatos visíveis`);
        await shot(small, `08-tela-${width}x${height}`);
      }
      await small.setViewportSize({ width: 375, height: 550 });
      await sleep(1000);
    }
    const plans = [right, right, [right[1], right[0], ...right.slice(2)], null, [...right].reverse()];
    const points = [];
    for (const [i, p] of players.entries()) {
      if (plans[i]) check(await arrange(p, plans[i]), `rodada ${round}: ${p.nick} arrastou os fatos`);
      const final = (await order(p)).map((f) => f.text);
      points.push(final.filter((t, j) => t === right[j]).length);
      if (p.nick === 'Bruno') await sleep(5000);
      if (round === 1 && i === 0) await shot(p, '04-rodada');
      if (!(round === 1 && p.nick === 'Elisa')) await click(p, 'Confirmar');
      if (round === 1 && p.nick === 'Elisa') await p.setViewportSize({ width: 420, height: 1200 });
    }
    if (round === 1) say('     esperando o tempo acabar para a Elisa...');
    for (const [i, p] of players.entries()) {
      await waitFor(p, has('ponto(s)'), 'resultado', 75000);
      const got = (await allText(p)).match(/Você fez (\d+) ponto/)?.[1];
      totals[p.nick] += points[i];
      check(Number(got) === points[i], `rodada ${round}: ${p.nick} esperava ${points[i]} ponto(s), viu ${got}`);
    }
    await sleep(2000);
    await shot(host, `05-resultado-${round}`);
  }

  await click(host, 'Ver placar final');
  const rankings = [];
  for (const p of players) {
    await waitFor(p, has('Voltar ao início'), 'placar final');
    await sleep(500);
    const found = (await nodes(p)).flatMap((n) => [...n.label.matchAll(/(\d)º (\S+)\s+Tempo total: ([^\n|]+)/g)]);
    rankings.push(found.map((f) => `${f[1]}º ${f[2]} (${f[3].trim()})`).join(', '));
  }
  await sleep(1000);
  await shot(host, '06-placar-anfitriao');
  await shot(players[4], '07-placar-elisa');
  say(`     pontos esperados: ${JSON.stringify(totals)}`);
  say(`     placar: ${rankings[0]}`);
  say(`     tela final: ${await allText(host)}`);
  check(rankings.every((r) => r === rankings[0]), 'placar final igual para os 5');
  check(rankings[0].indexOf('Ana') >= 0 && rankings[0].indexOf('Ana') < rankings[0].indexOf('Bruno'), 'empate decidido pelo tempo (Ana na frente do Bruno)');
} catch (e) {
  check(false, e.message);
  for (const p of players) await shot(p, `erro-${p.nick}`).catch(() => {});
} finally {
  say(`${failed} falha(s)`);
  fs.writeFileSync(`${OUT}/rede.txt`, traffic.join('\n') + '\n');
  fs.writeFileSync(`${OUT}/log.txt`, log.join('\n') + '\n');
  await browser.close();
  process.exit(failed ? 1 : 0);
}
