"use strict";
const el = id => document.getElementById(id);
const signal = el("sinal");
const example = [320, 700];
let recorded = null;
let taps = [];
let timer;
let audio;
let lightTimer;
function light() {
  const screen = el("visor");
  screen.classList.add("luz");
  clearTimeout(lightTimer);
  lightTimer = setTimeout(() => screen.classList.remove("luz"), 110);
}
let playbackToken = 0;
let graph = {times: [0, 320, 1020], duration: 1020};

function render() {
  const width = signal.clientWidth;
  const height = signal.clientHeight;
  const ratio = window.devicePixelRatio || 1;
  if (!width || !height) return;
  signal.width = Math.round(width * ratio);
  signal.height = Math.round(height * ratio);
  const ctx = signal.getContext("2d");
  if (!ctx) return;
  ctx.scale(ratio, ratio);
  const left = width * .095;
  const right = width * .79;
  const centers = graph.times.map(time => left + right * time / graph.duration);
  const middle = height * .53;
  ctx.strokeStyle = "#27492a";
  ctx.lineWidth = 2.2;
  ctx.lineJoin = "round";
  ctx.beginPath();
  for (let x = 0; x <= width; x += 1) {
    let amplitude = 0;
    for (const center of centers) {
      const distance = (x - center) / width;
      if (distance >= -.023 && distance <= .095) {
        const envelope = distance < 0 ? Math.exp(distance * 135) : Math.exp(-distance * 39);
        amplitude += (Math.sin(distance * 635) + .32 * Math.sin(distance * 1180)) * envelope;
      }
    }
    const y = middle - height * .43 * amplitude;
    if (x === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y);
  }
  ctx.stroke();
}
function showIntervals(gaps) {
  el("medida").textContent = gaps.map(gap => (gap / 1000).toLocaleString("pt-BR", {minimumFractionDigits: 2, maximumFractionDigits: 2}) + " s").join("   ·   ") || "—";
}
function draw(times, duration) {
  graph = {times, duration: Math.max(1, duration)};
  render();
}
function displayGaps(gaps) {
  draw([0, gaps[0], gaps[0] + gaps[1]], gaps[0] + gaps[1]);
  showIntervals(gaps);
}
function matches(reference, offered) {
  const speed = (offered[0] + offered[1]) / (reference[0] + reference[1]);
  return speed >= .72 && speed <= 1.38 && Math.abs(offered[0] / speed - reference[0]) <= 45 + .16 * Math.min(...reference);
}
function feedback(message) { el("feedback").textContent = message; }
function tap() {
  el("visor").classList.remove("acerto");
  light();
  ++playbackToken;
  clearTimeout(timer);
  const now = performance.now();
  if (taps.length && now - taps[taps.length - 1] > 1700) taps = [];
  const gap = now - taps[taps.length - 1];
  if (gap < 160) { feedback("Muito juntas. Deixe um espacinho entre as batidas."); }
  else taps.push(now);
  el("limpar").disabled = false;
  el("modo").textContent = recorded ? "REPETINDO O RITMO" : "CRIANDO SEU RITMO";
  el("contador").textContent = taps.length + " / 3";
  const relative = taps.map(value => Math.round(value - taps[0]));
  const gaps = relative.slice(1).map((value, index) => value - relative[index]);
  draw(relative, recorded ? recorded[0] + recorded[1] : Math.max(1200, relative[relative.length - 1]));
  showIntervals(gaps);
  if (taps.length < 3) {
    if (!(gap < 160)) feedback(taps.length === 1 ? "Primeira batida. Faça a segunda quando quiser." : "Falta uma. Você escolhe o tamanho da pausa.");
    timer = setTimeout(() => {
      taps = [];
      el("contador").textContent = "0 / 3";
      el("modo").textContent = recorded ? "TENTE OUTRA VEZ" : "CRIE SEU RITMO";
      if (recorded) displayGaps(recorded); else { draw([], 1200); showIntervals([]); }
      feedback("A pausa passou de 1,7 segundo. Comece as três batidas de novo.");
    }, Math.max(0, 1702 - (performance.now() - taps[taps.length - 1])));
    return;
  }
  taps = [];
  displayGaps(gaps);
  if (!recorded) {
    recorded = gaps;
    el("modo").textContent = "RITMO SALVO";
    el("ouvir").textContent = "Ouvir ritmo";
    feedback("Ritmo salvo. Agora faça as três batidas de novo, com as mesmas pausas.");
  } else {
    const match = matches(recorded, gaps) && gaps.every(gap => gap >= 160 && gap <= 1700);
    el("visor").classList.toggle("acerto", match);
    el("modo").textContent = match ? "ACERTOU" : "RITMO DIFERENTE";
    feedback(match ? "Acertou! Com o bloqueio ligado na placa, o Mac trancaria agora." : "As pausas mudaram. Ouça seu ritmo e tente repetir.");
  }
}
el("bater").addEventListener("click", tap);
el("bater").addEventListener("keydown", event => { if (event.repeat) event.preventDefault(); });
el("limpar").addEventListener("click", () => {
  ++playbackToken; clearTimeout(timer); taps = []; recorded = null;
  el("visor").classList.remove("acerto");
  el("contador").textContent = "3 / 3"; el("modo").textContent = "RITMO DE EXEMPLO";
  displayGaps(example); el("ouvir").textContent = "Ouvir exemplo"; el("limpar").disabled = true;
  feedback("Toque três vezes no botão e invente seu ritmo."); el("bater").focus();
});
el("ouvir").addEventListener("click", async () => {
  const token = ++playbackToken;
  el("visor").classList.remove("acerto");
  clearTimeout(timer); taps = [];
  const gaps = recorded || example;
  displayGaps(gaps); el("contador").textContent = "3 / 3";
  try {
    audio ||= new AudioContext();
    if (audio.state !== "running") await audio.resume();
    if (token !== playbackToken) return;
    const times = [0, gaps[0], gaps[0] + gaps[1]];
    for (const [index, delay] of times.entries()) {
      setTimeout(() => {
        if (token !== playbackToken) return;
        light();
        el("contador").textContent = (index + 1) + " / 3";
        const oscillator = audio.createOscillator();
        const volume = audio.createGain();
        const start = audio.currentTime;
        oscillator.frequency.setValueAtTime(880, start);
        oscillator.frequency.exponentialRampToValueAtTime(300, start + .05);
        volume.gain.setValueAtTime(.0001, start);
        volume.gain.exponentialRampToValueAtTime(.13, start + .004);
        volume.gain.exponentialRampToValueAtTime(.0001, start + .075);
        oscillator.connect(volume).connect(audio.destination);
        oscillator.start(start); oscillator.stop(start + .08);
      }, delay);
    }
    el("modo").textContent = recorded ? "SEU RITMO" : "RITMO DE EXEMPLO";
    feedback(recorded ? "Ouça o tempo entre as batidas e tente repetir no botão." : "Duas batidas próximas, depois uma mais espaçada. Agora invente o seu.");
  } catch { feedback("O navegador não conseguiu tocar o som. O botão Bater palma continua funcionando."); }
});
new ResizeObserver(render).observe(signal);
displayGaps(example);
