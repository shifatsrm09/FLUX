# Custom FTP / "Connect Custom Server" — Implementation Blueprint (FLUX Desktop)

> **Scope:** Windows Desktop (`FLUX` — C++20 / Qt 6 / QML / libVLC). Not applicable to iOS/Android.
>
> **Reference Server List:** [`resources/FTP/potential-ftp.json`](../resources/FTP/potential-ftp.json)
> Contains 34+ curated BDIX Movie, TV Series, and Web Series servers (excluding Live TV and Game servers), tagged by backend `type` (`http_directory`, `emby`, `web_portal`, `hybrid`), `fluxCompatibility`, and `urls`.

---

## 1. Problem Statement

FLUX currently supports three hardcoded BDIX media servers:
1. **Server 1 — Dhaka Flix** (`http://172.16.50.14/` — HTTP directory indexer)
2. **Server 2 — ICC FTP** (`http://10.16.100.244/` — custom web portal)
3. **Server 3 — Circle FTP** (`http://new.circleftp.net:5000/api` — REST API portal)

Because BDIX peering varies by ISP in Bangladesh, many users have access to other ISP-specific FTPs (e.g., SamOnline, FTPBD, RoarZone, DiscoveryFTP/DFlix, CTGHub/CTGFun, MovieHaat, EBox Live). The goal of **Connect Custom Server** is to let users paste their ISP's media server URL and immediately browse, search, and stream movies/series inside FLUX—without hardcoding every ISP in C++.

---

## 2. Potential Working Approaches

Almost all BDIX movie/series servers fall into one of four backend categories:

### Approach A: Universal Emby / Jellyfin Adapter *(Highest Value — Recommended)*
Many major BDIX servers (SamOnline, FTPBD, RoarZone, Rangdhanu, AkkaDukka, etc.) run **Emby** or **Jellyfin** (typically on port `8096`). Both share an almost identical REST API.
* **Auto-Detection:**
  `GET <baseUrl>/System/Info/Public`
  - Returns HTTP 200 JSON containing `ServerName`, `ProductName`, `Version`, `Id`.
* **Authentication (Optional):**
  - Some ISP Emby servers allow guest/public access; others require an ISP username/password.
  - `POST <baseUrl>/Users/AuthenticateByName` with `{"Username": "...", "Pw": "..."}` and header `X-Emby-Authorization`. Returns `AccessToken` + `User.Id`.
* **Search:**
  `GET <baseUrl>/Items?SearchTerm=<query>&Recursive=true&IncludeItemTypes=Movie,Series&Fields=Overview,ProductionYear,MediaSources`
* **Browse / Seasons / Episodes:**
  - Libraries: `GET <baseUrl>/Users/{userId}/Views`
  - Series Seasons: `GET <baseUrl>/Shows/{seriesId}/Seasons`
  - Episodes: `GET <baseUrl>/Shows/{seriesId}/Episodes?SeasonId={seasonId}`
* **Posters:**
  `GET <baseUrl>/Items/{itemId}/Images/Primary?maxWidth=400`
* **Direct Stream URL (for libVLC):**
  `<baseUrl>/Videos/{itemId}/stream?static=true&api_key={token}`
* **Pros:** One adapter unlocks dozens of ISP servers with native search, posters, seasons/episodes, and instant streaming.

### Approach B: Universal HTTP Directory Indexer *(Easiest — Reuses Existing FLUX Code)*
Servers like `http://media.ctgfun.com/`, `/Data` mirrors (DhakaFTP, FlixHub, KhulnaPlex, Mathanosto), and standard Apache/Nginx/`_h5ai`/Caddy file servers expose raw HTML directory listings.
* **Auto-Detection:**
  `GET <baseUrl>`
  - Check response HTML for `<title>Index of`, `_h5ai`, `<pre><a href=`, or a high ratio of `<a>` links ending in `/` or media extensions (`.mkv`, `.mp4`, `.avi`, `.m4v`).
* **Browse:**
  - Reuse FLUX's existing `FolderBrowser` HTML directory parser.
* **Search:**
  - Reuse FLUX's existing `SearchManager` directory crawler (crawl 1–2 levels deep from configured root paths, or cache directory tree in memory/SQLite for instant local search).
* **Direct Stream URL (for libVLC):**
  - Direct file URL resolved from `<a href>` relative to current directory.
* **Pros:** Minimal new code; works on any raw HTTP directory server automatically.

### Approach C: JSON-Driven Portal Templates *(Optional / Extensible)*
For custom web portals that follow a predictable pattern (e.g., WordPress REST API `/wp-json/wp/v2/posts?search=<q>` or simple HTML search forms `?s=<q>`):
* Define a declarative JSON schema in `resources/FTP/templates/` specifying:
  - `searchUrlTemplate` (e.g., `"{baseUrl}/?s={query}"`)
  - `resultSelector` / regex for title, link, poster
  - `streamExtractRegex` for `.mp4` / `.mkv` / `.m3u8`
* **Pros:** Allows adding new portals via JSON updates without recompiling C++.
* **Cons:** Fragile when portals redesign their HTML or add Cloudflare/JS rendering.

### Approach D: Dedicated C++ Adapters *(For Top Custom Portals Only)*
For high-traffic custom portals that don't use Emby or raw directory listings (e.g., **DiscoveryFTP / DFlix**, **MovieHaat**), write a targeted adapter in `SearchManager` + `FolderBrowser` just like ICC FTP and Circle FTP.

---

## 3. Recommended Implementation Strategy (What We Will Most Likely Use)

Implement a **2-Engine Universal Connector** (Approach A + Approach B) with an automatic probe:

1. **Auto-Detect Probe (`CustomServerProbe`):**
   When the user enters a URL (and optional username/password) in **Settings -> Media Servers -> Connect Custom Server**:
   - Step 1: Normalize URL (add `http://` if missing, strip trailing `/`).
   - Step 2: Probe `GET <url>/System/Info/Public` (timeout: 3s).
     - If valid JSON with `ServerName` -> Classify as **`emby`** (or `jellyfin`).
   - Step 3: Probe `GET <url>` (timeout: 3s).
     - If HTML matches Apache/Nginx/`_h5ai` directory listing -> Classify as **`http_directory`**.
   - Step 4: If neither matches -> Reject cleanly with a user-friendly message:
     *"Unsupported custom portal. Custom servers currently support Emby/Jellyfin (port 8096) and HTTP Directory FTPs."*

2. **Storage & Persistence (`UserStore`):**
   Store user-added custom servers in `UserStore` (JSON array in settings, e.g., `server/customServers`):
   ```json
   {
     "id": "custom_1",
     "name": "SamOnline",
     "baseUrl": "http://movie.sambd.net:8096",
     "type": "emby",
     "username": "",
     "token": "",
     "userId": "",
     "enabled": true
   }
   ```
   - Custom servers should be assigned dynamic server IDs (e.g., `100+` or string IDs) so they never collide with built-in Servers `1`, `2`, `3`.

3. **Backend Integration Points in FLUX:**
   - **`src/core/UserStore.h` / `UserStore.cpp`**:
     - Add `Q_PROPERTY(QVariantList customServers ...)` and `Q_INVOKABLE` methods: `probeCustomServer(url, callback)`, `addCustomServer(...)`, `removeCustomServer(id)`.
     - Include custom servers in startup connectivity checks (`autoDetectServer()`).
   - **`src/search/SearchManager.h` / `SearchManager.cpp`**:
     - Dispatch search by server `type`:
       - `http_directory` -> reuse Dhaka Flix directory search logic against the custom `baseUrl`.
       - `emby` -> query `/Items?SearchTerm=...&Recursive=true&IncludeItemTypes=Movie,Series` and map JSON results to `SearchResult`.
   - **`src/search/FolderBrowser.h` / `FolderBrowser.cpp`**:
     - For `http_directory` -> reuse existing HTML directory listing parser.
     - For `emby` -> fetch Seasons/Episodes via `/Shows/{id}/Seasons` and `/Shows/{id}/Episodes`, and resolve direct stream URLs (`/Videos/{id}/stream?static=true`).
   - **`src/search/MediaLibrary.h` / `MediaLibrary.cpp`**:
     - For `emby` -> dynamically populate categories from `/Users/{userId}/Views`.
     - For `http_directory` -> dynamically populate top-level folders from `<baseUrl>`.

4. **UI Integration Points (QML):**
   - **`qml/components/SettingsPanel.qml`**:
     - Add a **"Connect Custom Server"** card under Media Servers with:
       - URL input field
       - Optional Username / Password fields (shown if Emby requires auth)
       - **"Test & Connect"** button (triggers `probeCustomServer`, displays detected type + server name)
       - List of connected custom servers with Enable/Disable toggle and Remove button.
   - **`qml/SearchPage.qml`**:
     - Render enabled custom servers as additional segments in `searchServerSelector` (or a compact dropdown if > 4 servers are enabled).

---

## 4. Security & Safety Constraints

- **Allowed Schemes:** Only `http://` and `https://` (reject `file://`, `ftp://`, `javascript:`, etc.).
- **No Credential Leakage:** Never log `AccessToken` or passwords in `FLUX_LOG_*`.
- **Teleparty Compatibility:** Custom ISP servers are local to the user's ISP; when in a Teleparty session, warn or restrict sharing custom server URLs unless both peers can reach the same host.

---

## 5. Phased Execution Checklist

- [ ] **Phase 1:** Implement `UserStore` custom server storage + `probeCustomServer()` (Emby/Jellyfin + HTTP Directory detection).
- [ ] **Phase 2:** Wire `http_directory` custom servers into `SearchManager`, `FolderBrowser`, and `MediaLibrary`.
- [ ] **Phase 3:** Implement the Emby/Jellyfin REST client in `SearchManager`, `FolderBrowser`, and `MediaLibrary` (search, posters, seasons/episodes, direct stream).
- [ ] **Phase 4:** Add "Connect Custom Server" UI in `SettingsPanel.qml` and dynamic server selector support in `SearchPage.qml`.
- [ ] **Phase 5:** Test against live servers from [`resources/FTP/potential-ftp.json`](../resources/FTP/potential-ftp.json) (e.g., `http://media.ctgfun.com` for `http_directory`, and an Emby `:8096` server for `emby`).
