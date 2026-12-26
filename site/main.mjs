import {start} from './player.mjs';
const $ = id => document.getElementById(id);
const canvas = $('screen'), machine = $('machine');
let player, paused = false, audio = false, chosen = false;
function sound(on) {
  audio = on;
  player?.mute(!on);
  $('sound').textContent = on ? 'Sound on' : 'Sound off';
  $('sound').setAttribute('aria-pressed', String(on));
}
function unlock() {
  if (!chosen) { sound(true); chosen = true; }
}
function pause(value) {
  paused = value;
  player?.pause(value);
  $('pause').textContent = value ? 'Resume' : 'Pause';
}
function focus() { canvas.focus({preventScroll:true}); }
$('sound').onclick = () => { chosen = true; sound(!audio); focus(); };
$('pause').onclick = () => { pause(!paused); focus(); };
$('restart').onclick = () => { pause(false); player?.reset(); focus(); };
$('fast').onchange = e => { player?.fast(e.target.checked); focus(); };
$('tube').dataset.view = 'sharp';
for (const el of document.querySelectorAll('input[name=view]')) {
  el.onchange = () => { $('tube').dataset.view = el.value; focus(); };
}
function fullLabel(){
  $('full').textContent = document.fullscreenElement || machine.classList.contains('expand') ? 'Exit fullscreen' : 'Fullscreen';
}
document.addEventListener('fullscreenchange', fullLabel);
$('full').onclick = async () => {
  if (document.fullscreenElement) await document.exitFullscreen();
  else if (machine.requestFullscreen) {
    try { await machine.requestFullscreen(); } catch { machine.classList.toggle('expand'); }
  } else machine.classList.toggle('expand');
  fullLabel();
  focus();
};
canvas.addEventListener('pointerdown',unlock);
canvas.addEventListener('keydown',e => {
  if (e.code === 'Escape') { machine.classList.remove('expand'); fullLabel(); }
  if (['Space','KeyO','KeyP','KeyQ','KeyA','KeyM'].includes(e.code) || e.code.startsWith('Arrow')) unlock();
});
const held = new Map();
function touch(id, button) {
  const prior = held.get(id);
  if (button === prior) return;
  if (prior) {
    player?.key(prior.dataset.key,false);
    prior.classList.remove('held');
    held.delete(id);
  }
  if (button) {
    player?.key(button.dataset.key,true);
    button.classList.add('held');
    held.set(id,button);
  }
}
for (const b of document.querySelectorAll('[data-key]')) {
  b.onpointerdown = e => {
    e.preventDefault(); unlock(); b.setPointerCapture(e.pointerId); touch(e.pointerId,b);
  };
  b.onpointermove = e => {
    if (b.hasPointerCapture(e.pointerId)) touch(e.pointerId,document.elementFromPoint(e.clientX,e.clientY)?.closest('[data-key]'));
  };
  b.onlostpointercapture = e => touch(e.pointerId,null);
}
try {
  player = await start(canvas, text => { $('status').textContent = text; });
  player.fast($('fast').checked);
  player.mute(!audio);
  focus();
} catch (error) { $('status').textContent = error.message; }
