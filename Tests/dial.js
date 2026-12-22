'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const {spawn} = require('node:child_process');
const {once} = require('node:events');
const {setTimeout: sleep} = require('node:timers/promises');
const plugin = '../work/plugin/family.lachmish.gimbal.sdPlugin/';
const {actionID, displayID, translate, connect} = require(plugin + 'plugin.js');
const manifest = require(plugin + 'manifest.json');
const layout = require(plugin + manifest.Actions[0].Encoder.layout);
assert.deepEqual(layout.items.map(i=>i.key), ['grid','mode','position']);
assert.equal(manifest.Actions[0].UUID, actionID);
assert.deepEqual(manifest.Actions[0].Controllers, ['Encoder']);
assert.ok(!manifest.Profiles);
for (const item of layout.items) {
  const [x,y,w,h] = item.rect;
  assert.ok(x >= 0 && y >= 0 && x+w <= 200 && y+h <= 100);
}
for(const icon of [manifest.Icon, manifest.CategoryIcon, manifest.Actions[0].States[0].Image]) {
  for (const suffix of ['.png','@2x.png']) assert.ok(fs.existsSync(require.resolve(plugin + icon + suffix)));
}
for(const ticks of [0, 1.5, '1', -65536, undefined]) {
  assert.equal(translate({event:'dialRotate',payload:{ticks}}), null);
}
assert.equal(translate({event:'dialUp'}), null);
assert.equal(manifest.Actions[1].UUID, displayID);
assert.deepEqual(manifest.Actions[1].Controllers, ['Encoder']);
assert.equal(translate({action:displayID,event:'dialDown'}),'center');
assert.equal(translate({action:displayID,event:'dialUp'}),null);
assert.equal(translate({action:displayID,event:'touchTap',payload:{hold:false}}),'center');
assert.equal(translate({action:displayID,event:'touchTap',payload:{hold:true}}),'fullscreen');
assert.equal(translate({action:displayID,event:'dialRotate',payload:{ticks:-7}}),'display -7');
assert.equal(translate({action:displayID,event:'dialRotate',payload:{ticks:0}}),null);
assert.equal(translate({action:actionID,event:'touchTap',payload:{hold:true}}),'auto');
assert.equal(manifest.Actions.length,2);

class Deck extends EventTarget {
  sent = [];
  send(data) { this.sent.push(JSON.parse(data)); }
  simulate(event, payload = {}, action = actionID, context = 'dial1') {
    this.dispatchEvent(new MessageEvent('message',{data:JSON.stringify({action,context,event,payload})}));
  }
}
async function main() {
  const root = fs.mkdtempSync('work/bridge-');
  const socket = new Deck();
  const stop = connect(socket,'id','registerPlugin',root);
  let child;
  try {
    socket.dispatchEvent(new Event('open'));
    assert.deepEqual(socket.sent.shift(),{event:'registerPlugin',uuid:'id'});
    socket.simulate('willAppear');
    assert.equal(socket.sent.pop().payload.position,'Open app');
    child = spawn('work/test',[root],{stdio:['ignore','pipe','inherit']});
    await Promise.race([once(child.stdout,'data'),once(child,'exit').then(()=>{throw Error('Bridge exited')})]);
    async function check(mode, position, context = 'dial1') {
      const deadline = Date.now()+1600;
      while (Date.now() < deadline) {
        const f = socket.sent.findLast(entry=>entry.context===context);
        if (f?.payload?.mode === mode && f.payload.position === position) {
          assert.equal(f.event,'setFeedback');
          assert.equal(f.context,context);
          assert.match(f.payload.grid,/^data:image\/svg\+xml;base64,/);
          socket.sent = socket.sent.filter(entry=>entry.context!==context);
          return;
        }
        await sleep(4);
      }
      throw Error('Expected ' + mode + ' ' + position + ', received ' + JSON.stringify(socket.sent).slice(0,220));
    }
    const rotate = ticks => socket.simulate('dialRotate',{ticks,pressed:false});
    socket.simulate('willAppear');
    await check('Quarters','Top left');
    for (const p of ['Top right','Bottom right','Bottom left','Top left']) { rotate(1); await check('Quarters',p); }
    for (const p of ['Bottom left','Bottom right','Top right','Top left']) { rotate(-1); await check('Quarters',p); }
    rotate(7); await check('Quarters','Bottom left');
    rotate(-6); await check('Quarters','Top right');
    socket.simulate('dialDown'); socket.simulate('dialUp');
    await check('Halves','Free');
    rotate(-2); await check('Halves','Left');
    rotate(1); await check('Halves','Right');
    socket.simulate('touchTap',{hold:false}); await check('Halves','Maximized');
    socket.simulate('touchTap',{hold:true}); await check('Quarters','Maximized');
    socket.simulate('dialRotate',{ticks:3},'unrelated');
    rotate(1); await check('Quarters','Top left');
    const start = performance.now();
    for (let i=0;i<501;i++) rotate(1);
    await check('Quarters','Top right');
    console.log('PASS · virtual Stream Deck → plugin → real pipes → Swift engine → touch feedback');
    console.log('PASS · 501 clockwise events from top left → top right · '+(performance.now()-start).toFixed(1)+' ms including simulated feedback');
    const display = (event, payload = {}) => socket.simulate(event,payload,displayID,'dial2');
    display('willAppear');
    await check('Display 2','Upper','dial2');
    display('dialRotate',{ticks:1});
    await check('Display 3','Main','dial2');
    await check('Halves','Free');
    rotate(1); await check('Halves','Right');
    display('dialDown'); display('dialUp');
    await check('Halves','Free');
    rotate(-1); await check('Halves','Left');
    display('touchTap',{hold:false}); await check('Halves','Free');
    display('dialRotate',{ticks:-1});
    await check('Display 2','Upper','dial2');
    await check('Quarters','Free');
    rotate(3); await check('Quarters','Bottom right');
    display('touchTap',{hold:true}); await check('Quarters','Full screen');
    display('willDisappear');
    socket.sent.length = 0;
    rotate(-1); await check('Quarters','Top right');
    console.log('PASS · independent contexts, display moves, center, native toggle request and immediate rotation');
    socket.simulate('willDisappear');
    rotate(2);
    assert.equal(socket.sent.length,0);
    socket.dispatchEvent(new Event('close'));
  } finally {
    stop();
    if(child && child.exitCode==null) { child.kill(); await once(child,'exit'); }
    fs.rmSync(root,{recursive:true,force:true});
  }
}
main().catch(e => { console.error(e); process.exitCode = 1; });
