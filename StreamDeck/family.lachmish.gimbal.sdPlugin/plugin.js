'use strict';
const fs = require('node:fs');
const path = require('node:path');
const os = require('node:os');
const C = fs.constants;
const actionID = 'family.lachmish.gimbal.window';
const displayID = 'family.lachmish.gimbal.display';

function translate({action = actionID, event, payload = {}}) {
  const display = action === displayID;
  if (!display && action !== actionID) return null;
  switch (event) {
    case 'dialRotate': {
      const n = payload.ticks;
      return Number.isSafeInteger(n) && n !== 0 && Math.abs(n) <= 65535 ?
        (display ? 'display ' : 'turn ') + n : null;
    }
    case 'dialDown': return display ? 'center' : 'switch';
    case 'touchTap': return display ? (payload.hold ? 'fullscreen' : 'center') :
                                      (payload.hold ? 'auto' : 'max');
    case 'willAppear': return 'status';
    default: return null;
  }
}

function displayFeedback({screenNumber, screenCount, screenName, position, mode}) {
  const live = Number.isInteger(screenNumber) && screenNumber > 0 &&
               Number.isInteger(screenCount) && screenCount >= screenNumber;
  const highlighted = ['One display', 'Size limited', 'Full screen', 'Restoring'].includes(position);
  const label = live ? (highlighted ? position : String(screenName || '').slice(0, 14)) :
    (mode === 'Gimbal' ? position : 'Update app');
  const dots = [];
  if (live && screenCount <= 8) {
    for (let i = 1; i <= screenCount; i++) {
      const x = 63 + (i - (screenCount+1)/2) * 14;
      dots.push('<circle cx="' + x + '" cy="98" r="4.5" fill="' +
        (i === screenNumber ? '#56ECC2' : '#344D5F') + '"/>');
    }
  }
  const svg = '<svg xmlns="http://www.w3.org/2000/svg" width="126" height="108" viewBox="0 0 126 108">' +
    '<rect x="9" y="9" width="108" height="61" rx="9" fill="#152A37" stroke="#56ECC2" stroke-width="6"/>' +
    '<path d="M63 70v12 M42 82h42" stroke="#56ECC2" stroke-width="6" stroke-linecap="round"/>' +
    dots.join('') + '</svg>';
  return {mode:live ? 'Display ' + screenNumber : 'Display', position:label,
          grid:'data:image/svg+xml;base64,' + Buffer.from(svg).toString('base64')};
}

// Touch strip rectangles in the 126 × 108 viewBox, with six-point gutters.
const grids = {
  Halves: [['Left',3,3,57,102], ['Right',66,3,57,102]],
  Quarters: [['Top left',3,3,57,48], ['Top right',66,3,57,48],
             ['Bottom left',3,57,57,48], ['Bottom right',66,57,57,48]],
  Ultrawide: [['Left',3,3,27,102], ['Center',36,3,54,102], ['Right',96,3,27,102]]
};

function grid(mode, position) {
  let svg = '<svg xmlns="http://www.w3.org/2000/svg" width="126" height="108" viewBox="0 0 126 108">';
  const cells = Object.hasOwn(grids, mode) ? grids[mode] : grids.Quarters;
  for (const [label,x,y,width,height] of cells) {
    const lit = label === position || position === 'Maximized';
    const color = lit ? '#56ECC2' : '#344D5F';
    svg += '<rect rx="7" x="' + x + '" y="' + y + '" width="' + width +
           '" height="' + height + '" fill="' + color + '"/>';
  }
  return 'data:image/svg+xml;base64,' + Buffer.from(svg + '</svg>').toString('base64');
}

class Pipes {
  constructor(receive, root = path.join(os.homedir(), 'Library/Caches/family.lachmish.Gimbal')) {
    this.root = root;
    this.receive = receive;
    this.partial = '';
  }
  open(name, flags) {
    const file = path.join(this.root, name);
    const dir = fs.lstatSync(this.root), st = fs.lstatSync(file);
    if (!dir.isDirectory() || !st.isFIFO() || st.uid !== process.getuid() ||
        dir.uid !== process.getuid() || ((dir.mode | st.mode) & 0o077)) throw Error('Invalid pipe');
    return fs.openSync(file, flags | C.O_NONBLOCK | C.O_NOFOLLOW);
  }
  send(command) {
    try {
      if (this.out == null) {
        this.in = this.open('reply', C.O_RDWR);
        this.out = this.open('input', C.O_WRONLY);
      }
      const payload = Buffer.from(command + '\n');
      if (fs.writeSync(this.out, payload) !== payload.length) throw Error('Short write');
      this.poll();
      return true;
    } catch {
      this.close();
      return false; // Never replay a missed turn on a different window.
    }
  }
  poll() {
    clearTimeout(this.timer);
    const buf = Buffer.alloc(4096);
    let received = false;
    try {
      const n = fs.readSync(this.in, buf);
      if (n > 0) {
        const lines = (this.partial + buf.toString('utf8',0,n)).split('\n');
        this.partial = lines.pop();
        for (const line of lines) {
          try { this.receive(JSON.parse(line)); received = true; } catch { /* ignore malformed replies */ }
        }
      }
    } catch (e) {
      if (e.code !== 'EAGAIN' && e.code !== 'EWOULDBLOCK') return this.close();
    }
    if (this.in != null) {
      this.timer = setTimeout(() => this.poll(), received ? 120 : this.fastUntil > Date.now() ? 12 : 160);
    }
  }
  close() {
    clearTimeout(this.timer);
    for (const fd of [this.in, this.out]) if (fd != null) fs.closeSync(fd);
    this.in = this.out = null;
    this.partial = '';
  }
}

function connect(socket, uuid, registerEvent, root) {
  const contexts = new Map();
  let refresh;
  const send = data => socket.send(JSON.stringify(data));
  function render(feedback) {
    const {mode, position} = feedback;
    for (const [context, state] of contexts) {
      const payload = state.action === displayID ? displayFeedback(feedback) :
        {mode, position, grid:grid(mode, position)};
      const signature = JSON.stringify(payload);
      if (signature === state.previous) continue;
      send({event:'setFeedback', context, payload});
      state.previous = signature;
    }
  }
  const pipes = new Pipes(render, root);
  function issue(cmd) {
    pipes.fastUntil = Date.now() + 150;
    if (!pipes.send(cmd)) render({mode:'Gimbal', position:'Open app'});
  }
  function stop() { clearInterval(refresh); refresh = null; pipes.close(); }
  socket.addEventListener('open', () => send({event:registerEvent, uuid}));
  socket.addEventListener('message', ({data}) => {
    let message;
    try { message = JSON.parse(data); } catch { return; }
    const {action, context, event} = message;
    if (!context) return;
    if (action !== actionID && action !== displayID) return;
    if (event === 'willDisappear') {
      if (contexts.get(context)?.action !== action) return;
      contexts.delete(context);
      if (!contexts.size) stop();
      return;
    }
    if (event === 'willAppear') {
      contexts.set(context, {action, previous:null});
      if (!refresh) refresh = setInterval(() => issue('status'), 1000);
    }
    const cmd = translate(message);
    if (cmd && contexts.get(context)?.action === action) issue(cmd);
  });
  socket.addEventListener('close', stop);
  socket.addEventListener('error', stop);
  return stop;
}

if (require.main === module) {
  const argv = process.argv;
  const argument = name => argv.includes(name) ? argv[argv.indexOf(name) + 1] : null;
  const port = Number(argument('-port'));
  const uuid = argument('-pluginUUID'), event = argument('-registerEvent');
  if (!Number.isInteger(port) || port <= 0 || port > 65535 || !uuid || !event) process.exit(1);
  const socket = new WebSocket('ws://127.0.0.1:' + port);
  connect(socket, uuid, event);
}
module.exports = {translate, grid, Pipes, connect, actionID, displayID, displayFeedback};
