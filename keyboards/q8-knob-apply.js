// Writes main-pc's Q8 Pro layout (q8-pro-knob.json) onto precision's plain
// Keychron Q8 (knob, 3434:0181), over the cable.
//
//   node keyboards/q8-knob-apply.js           dry run: lists what would change
//   node keyboards/q8-knob-apply.js --write   writes it, reading every key back
//
// Why a script: the Keychron Launcher refuses the Pro's export on this board
// ("invalid configuration", the file carries the Pro's product id), and the
// plain Q8 runs older firmware (VIA protocol 10) that numbers its keycodes
// differently, so the values need translating anyway. This speaks VIA's raw-HID
// protocol to the board directly; access comes from the qmk udev rules in
// modules/common.nix. The Pro's Bluetooth and battery keys have no counterpart
// here and become transparent.
const fs = require("fs");
const path = require("path");

const ROWS = 5;
const COLS = 15;
const WRITE = process.argv[2] === "--write";

// The board shows up as three hidraw nodes; the raw-HID one is the interface
// whose report descriptor opens with usage page 0xFF60.
function findDevice() {
  for (const node of fs.readdirSync("/sys/class/hidraw")) {
    const base = `/sys/class/hidraw/${node}/device/`;
    if (!/HID_ID=0003:00003434:00000181/i.test(fs.readFileSync(base + "uevent", "utf8"))) continue;
    const desc = fs.readFileSync(base + "report_descriptor");
    if (desc[0] === 0x06 && desc[1] === 0x60 && desc[2] === 0xff) return "/dev/" + node;
  }
  throw new Error("no Keychron Q8 (3434:0181) found: is it plugged in by cable?");
}

const fd = fs.openSync(findDevice(), "r+");

// One 32-byte report out, one back. The reply echoes the request's first
// bytes; anything that does not is a stale report and is skipped.
function cmd(bytes, echo = bytes.length) {
  const out = Buffer.alloc(33); // leading 0: the report id
  Buffer.from(bytes).copy(out, 1);
  fs.writeSync(fd, out);
  for (let i = 0; i < 5; i++) {
    const inp = Buffer.alloc(32);
    fs.readSync(fd, inp, 0, 32, null);
    if (bytes.slice(0, echo).every((b, j) => inp[j] === b)) return inp;
  }
  throw new Error("no matching reply for command " + bytes);
}

// The Pro export's keycodes (current QMK numbering) -> this firmware's.
function translate(v) {
  if (v <= 0x1fff) return v; // basic keys, and keys with modifiers
  if (v >= 0x5220 && v <= 0x523f) return 0x5100 + (v - 0x5220); // MO(n)
  if (v >= 0x7820 && v <= 0x782a) return 0x5cc2 + (v - 0x7820); // RGB_*
  if (v === 0x7013) return 0x5c14; // NK_TOGG
  if (v >= 0x7e00 && v <= 0x7e05) return 0x5f80 + (v - 0x7e00); // Keychron's Mac keys
  if (v >= 0x7e0b && v <= 0x7e0e) return 0x0001; // Bluetooth, battery: Pro only
  throw new Error("unmapped keycode 0x" + v.toString(16));
}
const KNOB = { KC_VOLD: 0xaa, KC_VOLU: 0xa9, RGB_VAD: 0x5cca, RGB_VAI: 0x5cc9, KC_TRNS: 0x0001 };

const hex = (v) => "0x" + v.toString(16).padStart(4, "0");
const getKey = (l, r, c) => cmd([0x04, l, r, c], 4).readUInt16BE(4);
const getKnob = (l, cw) => cmd([0x14, l, 0, cw], 4).readUInt16BE(4);

const src = JSON.parse(fs.readFileSync(path.join(__dirname, "q8-pro-knob.json"), "utf8"));

const protocol = cmd([0x01]).readUInt16BE(1);
if (protocol !== 10) throw new Error(`VIA protocol ${protocol}, expected 10: the firmware changed, check translate() first`);
if (cmd([0x11])[1] !== src.keymap.length) throw new Error("layer count differs from the export");

let changes = 0;
src.keymap.forEach((layer, l) => {
  for (const key of layer) {
    if (key.row >= ROWS || key.col >= COLS) {
      if (key.val !== 0) throw new Error("the export has a key outside this board's matrix");
      continue;
    }
    const want = translate(key.val);
    const have = getKey(l, key.row, key.col);
    if (want === have) continue;
    changes++;
    console.log(`layer ${l} row ${key.row} col ${key.col}: ${hex(have)} -> ${hex(want)}`);
    if (!WRITE) continue;
    cmd([0x05, l, key.row, key.col, want >> 8, want & 255], 4);
    if (getKey(l, key.row, key.col) !== want) throw new Error("read-back mismatch");
  }
});
src.knob.forEach((knob, l) => {
  for (const [dir, cw] of [["left", 0], ["right", 1]]) {
    const want = KNOB[knob[dir]];
    if (want === undefined) throw new Error("unknown knob keycode " + knob[dir]);
    const have = getKnob(l, cw);
    if (want === have) continue;
    changes++;
    console.log(`layer ${l} knob ${dir}: ${hex(have)} -> ${hex(want)}`);
    if (!WRITE) continue;
    cmd([0x15, l, 0, cw, want >> 8, want & 255], 4);
    if (getKnob(l, cw) !== want) throw new Error("read-back mismatch");
  }
});
console.log(WRITE ? `written and verified: ${changes} changes` : `dry run: ${changes} changes`);
