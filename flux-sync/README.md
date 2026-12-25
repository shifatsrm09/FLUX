# FLUX Sync for Windows

The Windows client lives in `src/devices`. This directory contains the Cloudflare Worker and D1 schema. Sync is opt-in and independent of Teleparty. Only the primary FLUX process manages the sync journal.

## Link two devices

1. On the first device, open **Settings → Sync Devices → Start**.
2. On iPhone, scan the QR with Camera and tap the FLUX prompt. Alternatively, enter the 10 digits and choose **Join**. On Windows, you can also copy a screenshot of the QR code and select **Paste QR**. The code expires after five minutes.
3. Compare all three groups of characters on both screens. If they differ, cancel on both devices. When Windows shows the QR, choose **Codes match** once on the joining device. The Windows host sends the invitation automatically. Keep the QR and code private. Anyone with a valid code can join.
4. Once linked, both devices merge their existing online media records. Repeat from a linked device to add more devices. A group supports ten devices. The eight-character device identifiers in Settings help identify which device to remove.

Only link trusted devices. Any linked device can invite or remove another device. Unlinking revokes server access and keeps existing local copies. It does not rotate the shared key. Removing the final device requests deletion of the group's D1 records. Losing all linked devices loses access to the encrypted group. There is no password or account recovery.

## Data and timing

- FLUX retains its existing local stores. The sync journal, device token and key are protected with Windows DPAPI in `devices.dat` next to the local history file. Never distribute this file or include it in a support bundle.
- HTTP and HTTPS playback records include title, URL, playback position, duration, and last-played time. Continue Watching uses the existing 24-item view of the 300-entry local history. Bookmarks include display metadata and online URLs. Local files, video bytes, settings and downloads are excluded.
- A keyed record identifier uses the media URL and record type. Different mirrors can have separate entries. Resume lookup falls back to normalized episode titles or movies with years when the exact URL is missing.
- Playback checkpoints stay local during uninterrupted playback. Pause, stop, completion, file changes, history and bookmark edits, returning Home, hiding the window and exit trigger synchronization. The foreground socket receives change notifications. Opening or restoring the window catches up. **Sync now** requests an immediate exchange.
- Pending encrypted records remain in the journal until acknowledged. Exit allows up to 1.2 seconds for a final exchange. After a crash or disconnection other devices see only the last successful upload until the source reconnects.
- D1 holds a single ciphertext per record key including deletion markers. Newer client timestamps win and ties keep the first accepted write. Clock skew can affect ordering. Tombstones are retained so long-offline clients do not resurrect deleted items. Monitor database size and daily quotas. The compact local history limit is not a cap on cloud tombstones.
- Pairing uses ephemeral X25519 keys and an out-of-band comparison. Record encryption uses XChaCha20-Poly1305 with the record key and timestamp authenticated. The service sees group and device identifiers, revisions, times, encrypted sizes and connection metadata. The protocol has not undergone an independent security review.

## Cloudflare deployment

The API host is `flux-sync.flux-desktop.workers.dev`. The Worker routes requests under `/v1/` only. A browser visit to the root returns 404. The Worker uses the `flux-sync` D1 database, a SQLite-backed Durable Object class named `Hub` and two per-IP rate limit bindings. WebSockets use hibernation. Private keys and Cloudflare account credentials do not belong in the app or repository.

The database has already been provisioned in APAC. For a new account, create a D1 database named `flux-sync`, apply `schema.sql` and register a workers.dev subdomain. Set the host in `DeviceSocket.h` to match. For subsequent deployments from this directory use:

```sh
npm ci
cf deploy
```

Before public release, exercise pairing, rejection, offline edits, simultaneous edits, exit and restore, revocation and quota handling on two separate Windows profiles. The live service is rate limited per IP. It has no global admission control or per-group storage quota.

## Vendored desktop dependencies

- [Monocypher 4.0.2](https://github.com/LoupVaillant/Monocypher/tree/4.0.2) for key exchange and authenticated encryption
- [Nayuki QR Code generator 1.8.0](https://github.com/nayuki/QR-Code-generator/tree/v1.8.0) for pairing images
- [quirc 1.2](https://github.com/dlbeer/quirc/tree/v1.2) for reading a user-selected clipboard image

License notices are in the respective third_party directories and source headers.
