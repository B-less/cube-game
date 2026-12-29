// Talks to a running server like four phones would. Start `npm run dev` first.
// To test the live one: node test/rooms.mjs wss://…
const URL_ = process.argv[2] ?? "ws://127.0.0.1:8787";
const L = "BCDFGHJKLMNPQRSTVWXZ";
const code = () => Array.from({ length: 4 }, () => L[Math.floor(Math.random() * 20)]).join("");
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
let bad = 0;
const check = (what, ok, note = "") => { console.log(ok ? "ok  " : "FAIL", what, note); if (!ok) bad++; };

function phone(room, how, more = "", v = 1) {
	const ws = new WebSocket(`${URL_}/room/${room}?how=${how}&v=${v}${more}`);
	ws.binaryType = "arraybuffer";
	const p = { ws, got: [], bin: [], code: 0, say: (m) => ws.send(JSON.stringify(m)) };
	p.has = (t) => p.got.find((m) => m.t === t);
	ws.onmessage = (e) => e.data === "pong" ? (p.pong = true) : (typeof e.data === "string" ? p.got.push(JSON.parse(e.data)) : p.bin.push(new Uint8Array(e.data)));
	ws.onclose = (e) => (p.code = e.code);
	ws.onerror = () => {};
	return p;
}
async function until(f, ms = 5000) { for (let i = 0; i < ms / 20; i++) { if (f()) return true; await wait(20); } return false; }

const room = code();
const nobody = phone(code(), "join");
await until(() => nobody.code);
check("a room that does not exist is refused", nobody.code === 4004, nobody.code);
const a = phone(room, "make");
await until(() => a.has("hi"));
check("a room can be made", a.has("hi")?.id === 0);
const again = phone(room, "make");
await until(() => again.code);
check("a code in use cannot be made twice", again.code === 4009, again.code);
const old = phone(room, "join", "", 2);
await until(() => old.code);
check("another version is refused", old.code === 4002, old.code);
const b = phone(room, "join");
await until(() => b.has("hi") && a.has("in"));
check("a friend joins and both know", b.has("hi")?.id === 1 && b.has("hi").here.join() === "0" && a.has("in")?.from === 1);
const c = phone(room, "join"), d = phone(room, "join");
await until(() => c.has("hi") && d.has("hi"));
const e = phone(room, "join");
await until(() => e.code);
check("a fifth player is told it is full", e.code === 4001, e.code);
a.ws.send(new Uint8Array([7, 8, 9]));
await until(() => b.bin.length && c.bin.length && d.bin.length);
check("positions reach the others with the sender in front", [b, c, d].every((p) => p.bin[0]?.join() === "0,7,8,9") && !a.bin.length);
b.say({ t: "take", to: 0, from: 3 });
await until(() => a.has("take"));
await wait(150);
check("a message to one player reaches only them, honestly signed", a.has("take")?.from === 1 && !c.has("take") && !d.has("take"));
const key = b.has("hi").key;
const thief = phone(room, "back", "&id=1&key=wrong");
await until(() => thief.code || thief.has("hi"));
check("nobody can take a seat without its key", thief.code === 4001, thief.code);
const b2 = phone(room, "back", `&id=1&key=${key}`);
await until(() => b2.has("hi") && b.code);
check("a lost player gets the same seat back", b2.has("hi")?.id === 1 && b.code === 4010);
const bye = performance.now();
c.say({ t: "bye" }); // what the game does. A closed line alone is noticed too, but not always at once
c.ws.close();
const told = await until(() => a.got.some((m) => m.t === "out" && m.from === 2), 15000);
check("leaving is told to the others", told, `${(performance.now() - bye).toFixed(0)} ms, heard ${JSON.stringify(a.got.map((m) => [m.t, m.from ?? m.id]))}, c closed ${c.code}`);
d.say({ t: "in" });
await until(() => d.code);
check("a player cannot speak for the server", d.code === 4000, d.code);
for (let i = 0; i < 80; i++) b2.ws.send(new Uint8Array([1]));
await until(() => b2.code);
check("flooding is stopped", b2.code === 4008, b2.code);
await wait(100);
a.bin.length = 0;
const f = phone(room, "join");
await until(() => f.has("hi"));
const t0 = performance.now(); let round = 0;
for (let i = 0; i < 10; i++) { const n = a.bin.length; f.ws.send(new Uint8Array([i])); await until(() => a.bin.length > n); round++; }
check("messages arrive quickly", round === 10, `${((performance.now() - t0) / 10).toFixed(0)} ms each`);
a.ws.send("ping");
await until(() => a.pong);
check("the line answers a ping", a.pong === true);
a.ws.close(); f.ws.close();
await wait(300);
const late = phone(room, "join");
await until(() => late.code);
check("an empty room is gone", late.code === 4004, late.code);
console.log(bad ? `${bad} failed` : "all good");
process.exit(bad ? 1 : 0);
