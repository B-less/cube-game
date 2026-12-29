// The room server for the cube game. It runs on Cloudflare: one Durable Object per room.
//
// It only passes messages between the (at most four) players of a room. Every phone runs
// its own player, so nothing about the game is worked out here, and nothing is stored.
// There are no accounts: a player is a number from 0 to 3. Nicknames and room chat pass
// through like everything else and are never stored or read here.
//
//   GET /                                  "ok"
//   GET /room/BCDF?how=make|join&v=1       a WebSocket
//   GET /room/BCDF?how=back&v=1&id=2&key=… the same player again after a lost connection
//
// Binary messages (positions) go to everyone else, with the sender's number put in front.
// Text messages (JSON) go to everyone else, or only to player "to", with "from" filled in.
import { DurableObject } from "cloudflare:workers";

const SEATS = 4;
const CODE = /^[BCDFGHJKLMNPQRSTVWXZ]{4}$/; // no vowels, so no code spells a word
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
		const q = new URL(request.url).searchParams;
		const [client, server] = Object.values(new WebSocketPair());
		const why = this.enter(server, q.get("how"), Number(q.get("v")), Number(q.get("id") ?? -1), q.get("key"));
		if (why) {
			// Never seated, so an ordinary socket will do. The message says why, in case the close code gets lost.
			server.accept();
			server.send(JSON.stringify({ t: "no", why }));
			server.close(...WHY[why]);
		}
		return new Response(null, { status: 101, webSocket: client });
	}

	/** Gives the player a seat, or returns the reason why not. */
	enter(ws, how, v, id, key) {
		if (!Number.isInteger(v) || !["make", "join", "back"].includes(how)) return "bad";
		this.sweep();
		let here = this.players();
		if (how === "make" && here.length) return "taken";
		if (how === "join" && !here.length) return "room";
		if (here.some(([, p]) => p.v !== v)) return "old";
		if (how === "back" && Number.isInteger(id) && id >= 0 && id < SEATS) {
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
			id = [0, 1, 2, 3].find((n) => !here.some(([, p]) => p.id === n)) ?? -1;
			if (id < 0) return "full";
		}
		const me = { id, v, key: crypto.randomUUID() };
		this.ctx.acceptWebSocket(ws);
		ws.serializeAttachment(me);
		this.heard.set(ws, { at: Date.now(), from: Date.now(), n: 0 });
		ws.send(JSON.stringify({ t: "hi", id, key: me.key, here: here.map(([, p]) => p.id) }));
		this.tell(ws, JSON.stringify({ t: "in", from: id }));
		return null;
	}

	/** Everyone with a seat: [socket, {id, v, key}]. */
	players() {
		return this.ctx.getWebSockets().filter((w) => w.readyState === WebSocket.OPEN).map((w) => [w, w.deserializeAttachment()]).filter(([, p]) => p);
	}

	tell(from, message, to = -1) {
		for (const [w, p] of this.players()) {
			if (w === from || (to >= 0 && p.id !== to)) continue;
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
			return this.tell(ws, out);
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
		m.from = p.id;
		this.tell(ws, JSON.stringify(m), to);
	}

	webSocketClose(ws) {
		this.leave(ws);
	}

	webSocketError(ws) {
		this.leave(ws);
	}
}
