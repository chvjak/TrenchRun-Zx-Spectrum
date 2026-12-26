import assert from 'node:assert/strict';
import {readFileSync as file} from 'node:fs';
import {Plus3} from '../site/emulator/plus3.mjs';

const read = name => file(new URL('../' + name, import.meta.url));
const roms = [0,1,2,3].map(n => read(`site/plus3-${n}.rom`));
const wasm = await WebAssembly.compile(read('site/plus3.wasm'));
const disk = read('build/trench-run.dsk');
const symbols = Object.fromEntries([...read('build/glasscut.sym').toString()
    .matchAll(/^([\w.]+): EQU (0x[0-9A-F]+)/gmi)].map(m => [m[1],Number(m[2])]));

function until(m, condition, limit, label) {
  for (let n = 0; n < limit; n++) {
    if (condition()) return n;
    m.runFrame();
  }
  assert.fail(label + ' timed out at PC ' + m.pc.toString(16));
}

async function boot(skip) {
  const m = await Plus3.create(wasm, roms);
  m.setDrive(0,1,40);
  m.insertDisk(0,disk,{writeProtected:true});
  for (let frame=0; frame<120; frame++) {
    if (frame === 110 || frame === 115) m.setKey(6,1,frame === 110);
    m.runFrame();
  }
  until(m, () => m.im === 2, 900, 'film load');
  assert(!m.paging.motor);
  const loaded = m.fdc().sectorsRead;
  const start = m.frames;
  for (let i=0; i<100; i++) m.runFrame();
  if (skip) {
    m.setKey(7,1,true);
    for (let i=0; i<10; i++) m.runFrame();
    m.setKey(7,1,false);
  }
  until(m, () => m.im === 1, 660, 'end of film');
  const duration = m.frames-start;
  assert(skip ? duration < 150 : duration >= 630);
  until(m, () => m.im === 2 && m.peek(symbols.demo) === 1, 900, 'game title');
  const stats = m.fdc();
  assert(stats.sectorsRead > loaded);
  assert.equal(stats.errors,0);
  assert.equal(stats.overruns,0);
  assert(!stats.motor && !m.paging.motor);
  // These two banks contain only immutable game data at the title.
  const snapshot = read('build/glasscut.sna');
  for (const [bank,index] of [[1,0],[3,1]]) {
    const off = 49183 + 16384*index;
    assert(Buffer.from(m.bank(bank)).equals(snapshot.subarray(off,off+16384)), 'bank ' + bank);
  }
  m.setKey(7,1,true);
  until(m, () => m.peek(symbols.demo) === 0, 60, 'fire');
  m.setKey(7,1,false);
  until(m, () => m.peek(symbols.streaming) === 1, 200, 'dive');
  assert.equal(m.peek(symbols.hull),16);
  m.setKey(5,1,true);
  until(m, () => m.peek(symbols.turn) >= 3, 40, 'bank right');
  m.setKey(5,1,false);
  m.setKey(7,1,true);
  until(m, () => m.peek(symbols.bolt_tab) !== 0, 40, 'laser');
  console.log(skip ? 'Skip' : 'Full film', duration, 'refreshes,', stats.sectorsRead,
              'sectors, no errors or overruns, motor stopped, bank and fire PASS');
}
await boot(false);
await boot(true);
