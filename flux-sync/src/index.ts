import { DurableObject } from "cloudflare:workers";

interface Bindings {
	HUB: DurableObjectNamespace<Hub>;
	DB: D1Database;
	LIMIT: RateLimit;
	PAIR_LIMIT: RateLimit;
}
type Row = { k: string; t: number; data: string };
type Member = { id: string; added: number };
type Peer = { pub: string; id: string; expires: number };
const hash = /^[a-f0-9]{64}$/;
const reject = (status = 400) => new Response(null, { status });
const reply = (body: unknown) => Response.json(body, { headers: { "Cache-Control": "no-store" } });
const revoked = () => Response.json({ revoked: true }, { status: 403 });
const digest = async (s: string) =>
	Array.from(
		new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(s))),
		(b) => b.toString(16).padStart(2, "0"),
	).join("");

export default {
	async fetch(req: Request, env: Bindings) {
		const path = new URL(req.url).pathname;
		const pair = /^\/v1\/pair\/(host|join)$/.test(path);
		const create = path === "/v1/create";
		if (!pair && !create && !["/v1/events", "/v1/sync", "/v1/add", "/v1/remove"].includes(path))
			return reject(404);
		const ws = pair || path === "/v1/events";
		if (
			req.method !== (ws ? "GET" : "POST") ||
			(ws && req.headers.get("Upgrade")?.toLowerCase() !== "websocket")
		)
			return reject(405);
		if (
			!ws &&
			(!req.headers.has("Content-Length") || Number(req.headers.get("Content-Length")) > 512000)
		)
			return reject(413);
		const key = req.headers.get("CF-Connecting-IP") || "unknown";
		if (!(await (pair || create ? env.PAIR_LIMIT : env.LIMIT).limit({ key })).success)
			return reject(429);
		const room = req.headers.get("X-Room") || "";
		if (!(pair ? /^\d{10}$/ : hash).test(room)) return reject();
		return env.HUB.getByName((pair ? "pair:" : "room:") + room).fetch(req);
	},
} satisfies ExportedHandler<Bindings>;

// One hibernating hub per temporary pairing code or linked group.
// The Worker never receives a group encryption key or plaintext media record.
export class Hub extends DurableObject<Bindings> {
	async fetch(req: Request) {
		const path = new URL(req.url).pathname;
		if (path.startsWith("/v1/pair/")) return this.pair(req, path.endsWith("/host"));
		const room = req.headers.get("X-Room")!;
		const token = req.headers.get("Authorization")?.match(/^Bearer ([a-f0-9]{64})$/)?.[1];
		if (!token) return reject(401);
		const id = await digest(token);
		const store = this.ctx.storage;
		if (path === "/v1/create") {
			if (room !== (await digest("flux:" + token))) return reject(403);
			return store.transaction(async (txn) => {
				const existing = await txn.get<Member[]>("members");
				if (!existing) {
					await txn.put("members", [{ id, added: Date.now() }]);
					await txn.setAlarm(Date.now() + 600000);
				}
				return reply({ ok: true });
			});
		}
		const members = await store.get<Member[]>("members");
		if (!members?.some((m) => m.id === id)) return revoked();
		if (path === "/v1/events") {
			const [client, server] = Object.values(new WebSocketPair());
			for (const old of this.ctx.getWebSockets(id)) old.close(1000, "Reconnected");
			this.ctx.acceptWebSocket(server, [id]);
			server.send("ready");
			return new Response(null, { status: 101, webSocket: client });
		}
		const body = await req.json<{ id: string; since: number; rows: Row[] }>().catch(() => null);
		if (!body) return reject();
		if (path === "/v1/add" || path === "/v1/remove") {
			if (!hash.test(body.id)) return reject();
			const result = await store.transaction(async (txn) => {
				let list = (await txn.get<Member[]>("members")) || [];
				if (!list.some((m) => m.id === id)) return null;
				if (path === "/v1/add") {
					if (list.length >= 10) return null;
					await txn.deleteAlarm();
					await txn.put("activated", true);
					if (!list.some((m) => m.id === body.id)) list.push({ id: body.id, added: Date.now() });
				} else list = list.filter((m) => m.id !== body.id);
				await txn.put("members", list);
				return list;
			});
			if (!result) return reject(409);
			if (path === "/v1/remove") {
				for (const socket of this.ctx.getWebSockets(body.id)) socket.close(4003, "Unlinked");
				if (!result.length)
					await this.env.DB.prepare("DELETE FROM changes WHERE room=?").bind(room).run();
			}
			this.notify(id);
			return reply({ members: result });
		}
		const { since, rows } = body;
		if (
			!Number.isSafeInteger(since) ||
			since < 0 ||
			!Array.isArray(rows) ||
			rows.length > 25 ||
			rows.some(
				(r) =>
					!r ||
					!hash.test(r.k) ||
					!Number.isSafeInteger(r.t) ||
					r.t <= 0 ||
					r.t > Date.now() + 86400000 ||
					typeof r.data !== "string" ||
					r.data.length > 18000,
			)
		)
			return reject();
		// Reject requests whose device was removed while its body was arriving.
		if (!(await store.get<Member[]>("members"))?.some((m) => m.id === id)) return revoked();
		const db = this.env.DB;
		// Replace each key in place with a fresh revision. Old retries cannot undo newer changes.
		const writes = rows.map((r) =>
			db
				.prepare(
					"INSERT INTO changes(room,k,t,data) VALUES(?,?,?,?) ON CONFLICT(room,k) DO UPDATE SET rev=excluded.rev,t=excluded.t,data=excluded.data WHERE excluded.t>changes.t",
				)
				.bind(room, r.k, r.t, r.data),
		);
		const read = db
			.prepare("SELECT rev,k,t,data FROM changes WHERE room=? AND rev>? ORDER BY rev LIMIT 50")
			.bind(room, since);
		const batch = await db.batch([...writes, read]);
		const delta = batch.pop()!.results;
		if (batch.some((r) => r.meta.changes)) this.notify(id);
		const current = await store.get<Member[]>("members");
		if (!current?.some((m) => m.id === id)) {
			if (!current?.length) await db.prepare("DELETE FROM changes WHERE room=?").bind(room).run();
			return revoked();
		}
		return reply({ members: current, rows: delta, more: delta.length === 50 });
	}

	notify(sender: string) {
		for (const socket of this.ctx.getWebSockets()) {
			if (this.ctx.getTags(socket).includes(sender)) continue;
			try {
				socket.send("changed");
			} catch {
				/* reconnect fetches missed changes */
			}
		}
	}

	async pair(req: Request, host: boolean) {
		const pub = req.headers.get("X-Public") || "",
			id = req.headers.get("X-Device") || "";
		if (!hash.test(pub) || !hash.test(id)) return reject();
		const other = this.ctx.getWebSockets("host")[0];
		if (host ? this.ctx.getWebSockets().length : !other || this.ctx.getWebSockets("guest").length)
			return reject(409);
		const first: Peer | undefined = other?.deserializeAttachment();
		const expires = first?.expires ?? Date.now() + 300000;
		if (expires <= Date.now()) return reject(410);
		const [client, server] = Object.values(new WebSocketPair());
		this.ctx.acceptWebSocket(server, [host ? "host" : "guest"]);
		server.serializeAttachment({ pub, id, expires });
		if (host) {
			await this.ctx.storage.setAlarm(expires);
			server.send("ready");
		} else {
			server.send(JSON.stringify(first));
			other.send(JSON.stringify({ pub, id, expires }));
		}
		return new Response(null, { status: 101, webSocket: client });
	}

	webSocketMessage(ws: WebSocket, data: string | ArrayBuffer) {
		const peer: Peer | null = ws.deserializeAttachment();
		const guest = this.ctx.getWebSockets("guest")[0];
		if (
			peer &&
			peer.expires > Date.now() &&
			this.ctx.getTags(ws).includes("guest") &&
			data === "confirmed"
		) {
			this.ctx.getWebSockets("host")[0]?.send("confirmed");
			return;
		}
		if (
			!peer ||
			peer.expires <= Date.now() ||
			!guest ||
			!this.ctx.getTags(ws).includes("host") ||
			typeof data !== "string" ||
			data.length > 1024
		)
			return ws.close(1008, "Invalid message");
		guest.send(data);
		ws.send("sent");
		guest.close(1000, "Linked");
		ws.close(1000, "Linked");
	}
	webSocketClose(ws: WebSocket, code: number) {
		if (ws.deserializeAttachment()) this.endPair();
		if (ws.readyState < 2) ws.close(code === 1000 ? 1000 : 1001);
	}
	endPair() {
		for (const socket of this.ctx.getWebSockets()) socket.close(1000, "Pairing ended");
	}
	async alarm() {
		// Expire unused new groups and temporary pairing sockets.
		await this.ctx.storage.transaction(async (txn) => {
			const members = await txn.get<Member[]>("members");
			if (members?.length === 1 && !(await txn.get<boolean>("activated")))
				await txn.delete("members");
		});
		this.endPair();
	}
}
