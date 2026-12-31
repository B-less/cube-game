// The room server for the cube game. It runs on Cloudflare: one Durable Object per room.
//
// It only passes messages between the players of a room. A room has four seats. A private
// room is alone on its map. An open room shares its map with up to three other rooms: then
// one object holds all sixteen seats, 0 to 3 for the first room, 4 to 7 for the second, ...
// Every phone runs its own player, so nothing about the game is worked out here, and
// nothing is stored.
// There are no accounts: a player is a number from 0 to 15. Nicknames and room chat pass
// through like everything else and are never stored or read here.
//
//   GET /                                  "ok"
//   GET /room/BCDF?how=make|join&v=1       a WebSocket
//   GET /room/BCDF?how=back&v=1&id=2&key=… the same player again after a lost connection
// &open=1 makes (or comes back to) an open room; the server chooses its code. &w=1 says that
// the game knows about shared maps. The first letter of an open room's code names its map.
//
// Binary messages (positions) go to everyone else, with the sender's number put in front.
// Text messages (JSON) go to everyone else, or only to player "to", with "from" filled in.
// With "team" they stay inside the sender's own room.
import { DurableObject } from "cloudflare:workers";

const SEATS = 4;
const ROOMS = 4; // on one shared map
const LETTERS = "BCDFGHJKLMNPQRSTVWXZ"; // no vowels, so no code spells a word
const CODE = /^[BCDFGHJKLMNPQRSTVWXZ]{4}$/;
const NEAR = 280; // metres: further away, strangers only need to know roughly where somebody is
const ROUGHLY = 900; // milliseconds between two such messages
const MAX_BINARY = 200;
const MAX_TEXT = 1200;
const PER_SECOND = 40; // the game sends about 10
const SILENT = 20_000; // a phone that is gone does not always say goodbye
const WHY = { room: [4004, "no such room"], full: [4001, "room is full"], old: [4002, "different version"], taken: [4009, "code in use"], bad: [4000, "bad request"], fast: [4008, "too many messages"], gone: [4010, "replaced"], silent: [4011, "silent"] };

export default {
	async fetch(request, env) {
		const url = new URL(request.url);
		if (url.pathname === "/") return new Response("ok");
		const code = url.pathname.match(/^\/room\/([A-Z]{4})$/)?.[1];
		if (!code || !CODE.test(code)) return new Response("not found", { status: 404 });
		if (request.headers.get("Upgrade")?.toLowerCase() !== "websocket") return new Response("this is a WebSocket address", { status: 426 });
		const q = url.searchParams;
		const how = q.get("how");
		if (q.get("open") === "1" && how === "make") {
			for (const letter of LETTERS) {
				const map = env.ROOMS.getByName("map-" + letter);
				const mine = await map.free(letter);
				if (!mine) continue;
				url.pathname = "/map/" + mine;
				return map.fetch(new Request(url, request));
			}
		} else if (how === "join" || how === "back") {
			const map = env.ROOMS.getByName("map-" + code[0]);
			if (q.get("open") === "1" || (await map.has(code))) {
				url.pathname = "/map/" + code;
				return map.fetch(new Request(url, request));
			}
		}
		return env.ROOMS.getByName(code).fetch(request);
	},
};

export class Room extends DurableObject {
	constructor(ctx, env) {
		super(ctx, env);
		// Rates and last-heard times live in memory only. After a sleep everybody starts fresh.
		this.heard = new Map();
		// Lets a phone find out that its line is dead. Answered without waking the room.
		ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair("ping", "pong"));
	}

	fetch(request) {
		const url = new URL(request.url);
		const q = url.searchParams;
		const [, kind, code] = url.pathname.split("/");
		const [client, server] = Object.values(new WebSocketPair());
		const why = this.enter(server, q.get("how"), Number(q.get("v")), Number(q.get("id") ?? -1), q.get("key"), kind === "map" ? code : "", q.get("w") === "1");
		if (why) {
			// Never seated, so an ordinary socket will do. The message says why, in case the close code gets lost.
			server.accept();
			server.send(JSON.stringify({ t: "no", why }));
			server.close(...WHY[why]);
		}
		return new Response(null, { status: 101, webSocket: client });
	}

	/** The place of an open room on this map, or -1. */
	place(code) {
		const p = this.players().find(([, q]) => q.code === code)?.[1];
		return p ? Math.floor(p.id / SEATS) : -1;
	}

	has(code) {
		return this.place(code) >= 0;
	}

	/** A code for one more open room on this map, or "" when there is no place. */
	free(letter) {
		this.sweep();
		if (this.empty() < 0) return "";
		for (;;) {
			let code = letter;
			for (let i = 0; i < 3; i++) code += LETTERS[Math.floor(Math.random() * LETTERS.length)];
			if (!this.has(code)) return code;
		}
	}

	empty(wish = -1) {
		const used = new Set(this.players().map(([, p]) => Math.floor(p.id / SEATS)));
		if (wish >= 0 && wish < ROOMS && !used.has(wish)) return wish;
		for (let i = 0; i < ROOMS; i++) if (!used.has(i)) return i;
		return -1;
	}

	/** Gives the player a seat, or returns the reason why not. "code" is only set on a shared map. */
	enter(ws, how, v, id, key, code, knows) {
		if (!Number.isInteger(v) || !["make", "join", "back"].includes(how)) return "bad";
		if (code && !knows) return "old";
		this.sweep();
		let first = 0; // the first seat of this player's room
		if (code) {
			let place = this.place(code);
			if (place < 0) {
				if (how === "join") return "room";
				place = this.empty(how === "back" && Number.isInteger(id) ? Math.floor(id / SEATS) : -1);
				if (place < 0) return "full";
			}
			first = place * SEATS;
		}
		const all = this.players();
		let here = all.filter(([, p]) => p.id >= first && p.id < first + SEATS);
		if (how === "make" && here.length) return "taken";
		if (how === "join" && !here.length) return "room";
		if (here.some(([, p]) => p.v !== v)) return "old";
		if (how === "back" && Number.isInteger(id) && id >= first && id < first + SEATS) {
			const old = here.find(([, p]) => p.id === id);
			if (old) {
				if (old[1].key !== key) id = -1;
				else {
					this.refuse(old[0], "gone");
					here = here.filter(([w]) => w !== old[0]);
				}
			}
		} else id = -1;
		if (id < 0) {
			id = [0, 1, 2, 3].map((n) => first + n).find((n) => !here.some(([, p]) => p.id === n)) ?? -1;
			if (id < 0) return "full";
		}
		const others = this.players().map(([, p]) => p.id);
		const me = { id, v, key: crypto.randomUUID(), code };
		this.ctx.acceptWebSocket(ws);
		ws.serializeAttachment(me);
		this.heard.set(ws, { at: Date.now(), from: Date.now(), n: 0 });
		ws.send(JSON.stringify({ t: "hi", id, key: me.key, here: others, ...(code ? { code } : {}) }));
		this.tell(ws, JSON.stringify({ t: "in", from: id }));
		return null;
	}

	/** Everyone with a seat: [socket, {id, v, key}]. */
	players() {
		return this.ctx.getWebSockets().filter((w) => w.readyState === WebSocket.OPEN).map((w) => [w, w.deserializeAttachment()]).filter(([, p]) => p);
	}

	tell(from, message, to = -1, only = null) {
		for (const [w, p] of this.players()) {
			if (w === from || (to >= 0 && p.id !== to) || (only && !only(w, p))) continue;
			try {
				w.send(message);
			} catch {
				// it closed a moment ago; webSocketClose tells the others
			}
		}
	}

	refuse(ws, why) {
		ws.serializeAttachment(null);
		this.heard.delete(ws);
		try {
			ws.close(...WHY[why]);
		} catch {
			// already closed
		}
	}

	leave(ws, why) {
		const p = ws.deserializeAttachment();
		if (why) this.refuse(ws, why);
		else {
			ws.serializeAttachment(null);
			this.heard.delete(ws);
		}
		if (p) this.tell(ws, JSON.stringify({ t: "out", from: p.id }));
	}

	/** Frees the seats of phones that have gone quiet. */
	sweep() {
		const now = Date.now();
		for (const [w] of this.players()) {
			const h = this.heard.get(w);
			if (!h) this.heard.set(w, { at: now, from: now, n: 0 });
			else if (now - h.at > SILENT) this.leave(w, "silent");
		}
		this.swept = now;
	}

	/** On a shared map: who needs this position now? The own room and whoever is close, always. */
	nearby(p, h, message, now) {
		if (message.byteLength < 20) return null;
		const view = new DataView(message);
		h.x = view.getFloat32(8, true);
		h.z = view.getFloat32(16, true);
		if (now - (h.told ?? 0) >= ROUGHLY) {
			h.told = now;
			return null;
		}
		const room = Math.floor(p.id / SEATS);
		return (w, o) => {
			if (Math.floor(o.id / SEATS) === room) return true;
			const other = this.heard.get(w);
			return !other || other.x === undefined || !(Math.hypot(other.x - h.x, other.z - h.z) > NEAR);
		};
	}

	webSocketMessage(ws, message) {
		const p = ws.deserializeAttachment();
		if (!p) return;
		const now = Date.now();
		const h = this.heard.get(ws) ?? { at: now, from: now, n: 0 };
		this.heard.set(ws, h);
		h.at = now;
		if (now - h.from >= 1000) {
			h.from = now;
			h.n = 0;
		}
		if (++h.n > PER_SECOND) return this.leave(ws, "fast");
		if (now - (this.swept ?? 0) > 5000) this.sweep();
		if (typeof message !== "string") {
			if (message.byteLength > MAX_BINARY) return this.leave(ws, "bad");
			const out = new Uint8Array(message.byteLength + 1);
			out[0] = p.id;
			out.set(new Uint8Array(message), 1);
			return this.tell(ws, out, -1, p.code ? this.nearby(p, h, message, now) : null);
		}
		if (message.length > MAX_TEXT) return this.leave(ws, "bad");
		let m;
		try {
			m = JSON.parse(message);
		} catch {
			return this.leave(ws, "bad");
		}
		// "hi", "in", "out" and "no" may only come from the server itself
		if (!m || typeof m !== "object" || Array.isArray(m) || typeof m.t !== "string" || ["hi", "in", "out", "no"].includes(m.t)) return this.leave(ws, "bad");
		if (m.t === "bye") {
			this.leave(ws);
			try {
				ws.close(1000, "bye");
			} catch {
				// already closed
			}
			return;
		}
		const to = Number.isInteger(m.to) ? m.to : -1;
		const team = m.team === true;
		delete m.team;
		m.from = p.id;
		const room = Math.floor(p.id / SEATS);
		this.tell(ws, JSON.stringify(m), to, team ? (_, o) => Math.floor(o.id / SEATS) === room : null);
	}

	webSocketClose(ws) {
		this.leave(ws);
	}

	webSocketError(ws) {
		this.leave(ws);
	}
}
