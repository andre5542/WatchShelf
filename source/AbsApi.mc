using Toybox.Application;
using Toybox.Communications;
using Toybox.Lang;
using Toybox.Media;
using Toybox.System;
using Toybox.WatchUi;

// WatchShelf HTTP client. The watch talks ONLY to the sidecar: the server URL the
// user logs in with IS the sidecar's public URL (any HTTPS endpoint - a subdomain
// or a path). The sidecar proxies login + libraries to Audiobookshelf (which can
// stay fully internal) and serves lean lists + on-demand audio chunks. Auth is the
// ABS token obtained at login, passed as ?token=.
module AbsApi {

    // ---- config accessors (never crash if a setting is unset) --------------
    // Config comes from EITHER on-watch login (Application.Storage - works for a
    // sideloaded app) OR phone/Garmin-Connect settings (Application.Properties -
    // only available once the app is published to the Connect IQ Store). The
    // login values (Storage) win when present.
    function serverUrl() {
        var v = Application.Storage.getValue(Store.SERVER);
        if (v == null) { v = _prop(Settings.SERVER_URL); }
        if (v == null) { return null; }
        if (v.length() > 0 && v.substring(v.length() - 1, v.length()).equals("/")) {
            v = v.substring(0, v.length() - 1);
        }
        return v;
    }
    // Bearer token: the on-watch login token (Storage), else an API key (settings).
    function authToken() {
        var v = Application.Storage.getValue(Store.TOKEN);
        if (v == null) { v = _prop(Settings.API_KEY); }
        return v;
    }

    // ---- optional reverse-proxy header (issue #41) -------------------------
    // Users who expose the sidecar to the internet may want to gate it at a
    // reverse proxy: set a header here and have Caddy/nginx/Traefik drop any
    // request that lacks it. Both halves must be present or nothing is sent -
    // a name with no secret would just advertise the scheme.
    function proxyName()  { return _cfg(Store.PROXY_NAME, Settings.PROXY_NAME); }
    function proxyValue() { return _cfg(Store.PROXY_VALUE, Settings.PROXY_VALUE); }
    function hasProxyHeader() {
        return (proxyName() != null) && (proxyValue() != null);
    }

    // { name => secret } for the request options, or null when unconfigured.
    function proxyHeaders() {
        if (!hasProxyHeader()) { return null; }
        return { proxyName() => proxyValue() };
    }

    // GET/POST option builders. Every watch->sidecar call goes through these so
    // the proxy header cannot be forgotten on a new route - the failure mode
    // otherwise is a single unguarded request that the proxy rejects, which
    // looks like an unrelated intermittent fault. :headers is OMITTED entirely
    // rather than passed as null/{} when there is no header to send, keeping
    // the request byte-identical to before this feature for everyone else.
    function getOptions() {
        var o = { :method => Communications.HTTP_REQUEST_METHOD_GET,
                  :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON };
        var h = proxyHeaders();
        if (h != null) { o[:headers] = h; }
        return o;
    }

    function postOptions() {
        var headers = { "Content-Type" => Communications.REQUEST_CONTENT_TYPE_JSON };
        if (hasProxyHeader()) { headers[proxyName()] = proxyValue(); }
        return { :method => Communications.HTTP_REQUEST_METHOD_POST,
                 :headers => headers,
                 :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON };
    }

    // Storage (entered on the watch) wins over Properties (phone settings),
    // matching serverUrl()/authToken(). Empty strings count as unset.
    function _cfg(storeKey, settingKey) {
        var v = Application.Storage.getValue(storeKey);
        if ((v != null) && (v instanceof Lang.String) && (v.length() == 0)) { v = null; }
        if (v == null) { v = _prop(settingKey); }
        return v;
    }
    // ---- sidecar (server.js behind {server}/watchshelf-transcode) ----------
    // ALL heavy operations route through the sidecar: most books here are single
    // 200MB-1GB files the watch cannot download whole, so the sidecar serves lean
    // lists and cuts small on-demand chunks. Auth is the watch's own ABS token.
    // The server URL the user logged in with IS the sidecar base (they enter the
    // sidecar's full public URL - subdomain or same-domain path - directly).
    // During a sync, the download address takes over when there is one.
    function sidecarBase() {
        var home = syncing ? syncServer() : null;
        return (home != null) ? home : serverUrl();
    }

    // ---- optional download address -----------------------------------------
    // The watch drops the phone's connection for its own Wi-Fi during a sync, so
    // a server it only reaches through the phone (http://127.0.0.1, a relay app)
    // is gone just when the audio is fetched. This second address, typed in the
    // Downloaded menu (SyncAddress.mc), is used for every request a sync makes:
    // audio, positions and podcast checks. Unset, nothing changes.
    // A Storyteller+ server can send its own at sign-in (see saveDownload), and
    // then nobody types one. A typed address wins over that, except a .local
    // name (see fixedSyncServer).
    // SyncDelegate sets `syncing` for the length of a run. It isn't stored, so a
    // run that dies can't leave the foreground on the wrong address.
    var syncing = false;
    function syncServer() {
        var typed = fixedSyncServer();
        if ((typed != null) || !viaPhoneOnly()) { return typed; }
        var phone = Application.Storage.getValue(Store.PHONE_SERVER);
        return (phone != null) ? phone : Application.Storage.getValue(Store.HOME_SERVER);
    }
    // The typed address that a sync uses as it is, or null. The watch can't look
    // up a .local name, but the phone can. So with a sign-in through the phone,
    // such a name means the same as nothing typed: the phone finds the server
    // before each sync, and its address is free to change.
    function fixedSyncServer() {
        var typed = Application.Storage.getValue(Store.SYNC_SERVER);
        return ((typed != null) && viaPhoneOnly() && isLocalName(typed)) ? null : typed;
    }
    function isLocalName(url) {
        var start = url.find("://");
        var host = (start == null) ? url : url.substring(start + 3, url.length());
        var ends = ["/", ":"];
        for (var i = 0; i < ends.size(); ++i) {
            var at = host.find(ends[i]);
            if (at != null) { host = host.substring(0, at); }
        }
        var n = host.length();
        return (n > 6) && host.substring(n - 6, n).toLower().equals(".local");
    }
    // Does the phone say where to download from, not a typed address?
    function findsByPhone() {
        return viaPhoneOnly() && (fixedSyncServer() == null);
    }
    // Ask the phone before a sync (see PhoneAddress)? Not without the download
    // token: the answer can be a network that others share, where the sign-in
    // token must not go.
    function asksPhone() {
        return findsByPhone() && (Application.Storage.getValue(Store.SYNC_TOKEN) != null);
    }
    // Why a sync has nowhere to download from, as text for the user, or null
    // when it has an address. Without one, the sign-in address is left, and
    // during a sync that is the watch itself.
    function syncProblem() {
        if (!findsByPhone() || (syncServer() != null)) { return null; }
        if (needsSignIn()) { return WatchUi.loadResource(Rez.Strings.syncSignIn); }
        var note = Application.Storage.getValue(Store.PHONE_NOTE);
        if (note == null) { return WatchUi.loadResource(Rez.Strings.syncAskPhone); }
        if (note == 200) { return WatchUi.loadResource(Rez.Strings.syncNoAddress); }
        return WatchUi.loadResource(Rez.Strings.syncNoAnswer) + "\n(" + note + ")";
    }
    function needsSignIn() {
        return findsByPhone() && (Application.Storage.getValue(Store.SYNC_TOKEN) == null);
    }
    // The relay's port on the phone, and the server's address at home if known.
    function phoneQuestion() {
        var main = serverUrl();
        var host = main.substring(main.find("://") + 3, main.length());
        var slash = host.find("/");
        if (slash != null) { host = host.substring(0, slash); }
        var colon = host.find(":");
        var ask = { "port" => (colon == null) ? "80" : host.substring(colon + 1, host.length()) };
        var home = Application.Storage.getValue(Store.HOME_SERVER);
        if (home != null) { ask["home"] = home; }
        return ask;
    }
    // Keep the phone's answer. Anything else than an http address, or no
    // address at all, leaves the last one. True when it was an address.
    function savePhoneServer(url) {
        if (!(url instanceof Lang.String) || (url.find("http://") != 0)) { return false; }
        var main = serverUrl();
        url = fullServer(url, "http://", (withoutPath(main) != null) ? apiPath() : "");
        if (url == null) { return false; }
        var old = Application.Storage.getValue(Store.PHONE_SERVER);
        Application.Storage.setValue(Store.PHONE_SERVER, url);
        if ((old == null) || !old.equals(url)) { JobStore.retryNow(); }
        return true;
    }
    // The sign-in address is the phone itself. Any other address also works
    // over the watch's Wi-Fi, away from home too, so it stays in use.
    function viaPhoneOnly() {
        var main = serverUrl();
        return (main != null) && ((main.find("://127.0.0.1") != null)
            || (main.find("://localhost") != null));
    }
    // The download address can be plain http, so a sync there sends the token
    // that only fetches audio and exchanges positions, if the server gave one.
    function requestToken() {
        return usesDownloadToken()
            ? Application.Storage.getValue(Store.SYNC_TOKEN) : authToken();
    }
    function usesDownloadToken() {
        return syncing && (syncServer() != null)
            && (Application.Storage.getValue(Store.SYNC_TOKEN) != null);
    }
    // Keep the `download` part of a sign-in reply: { token, url }, both
    // optional, or null from a server that doesn't have it.
    function saveDownload(download) {
        if (!(download instanceof Lang.Dictionary)) { return; }
        var token = download["token"];
        var url = download["url"];
        if (token instanceof Lang.String) {
            Application.Storage.setValue(Store.SYNC_TOKEN, token);
            JobStore.retryNow();
        }
        if ((url instanceof Lang.String) && (url.find("http") == 0)) {
            Application.Storage.setValue(Store.HOME_SERVER, _noSlash(url));
            JobStore.retryNow();
        }
    }
    function dropDownload() {
        Application.Storage.deleteValue(Store.SYNC_TOKEN);
        Application.Storage.deleteValue(Store.HOME_SERVER);
        Application.Storage.deleteValue(Store.PHONE_SERVER);
        Application.Storage.deleteValue(Store.PHONE_NOTE);
    }

    // Save a typed download address, or clear it when nothing was typed. A bare
    // IP address gets http://: no public authority certifies a home address, so
    // https:// could not work there. The path is the one the sign-in uses.
    function saveSyncServer(text) {
        var url = null;
        if (text != null) {
            var main = serverUrl();
            url = fullServer(text, isIpAddress(text) ? "http://" : "https://",
                ((main == null) || (withoutPath(main) != null)) ? apiPath() : "");
        }
        if (url == null) {
            Application.Storage.deleteValue(Store.SYNC_SERVER);
        } else {
            Application.Storage.setValue(Store.SYNC_SERVER, url);
        }
        JobStore.retryNow();
    }
    // The other way round: the address in use for the menu, and only what was
    // typed for the keyboard. Saving an address that was found would fix it.
    function shortSyncServer() { return shortAddress(syncServer()); }
    function typedSyncServer() {
        return shortAddress(Application.Storage.getValue(Store.SYNC_SERVER));
    }
    function shortAddress(url) {
        url = shortServer(url);
        if (url.find("http://") == 0) {
            var bare = url.substring(7, url.length());
            if (isIpAddress(bare)) { return bare; }
        }
        return url;
    }
    // "192.168.1.20", with or without a port or path.
    function isIpAddress(text) {
        for (var i = 0; i < text.length(); ++i) {
            var c = text.substring(i, i + 1);
            if (c.equals(":") || c.equals("/")) { return i > 0; }
            if ("0123456789.".find(c) == null) { return false; }
        }
        return text.length() > 0;
    }

    // GET /list -> { books: [{id, title, author}] }. filterType is
    // "author"/"series"/"collection" (with filterId), or null for all books.
    function getBookList(libId, filterType, filterId, cb) {
        var params = { "lib" => libId, "token" => requestToken() };
        if (filterType != null && filterId != null) { params[filterType] = filterId; }
        Communications.makeWebRequest(
            sidecarBase() + "/list", params,
            getOptions(),
            cb);
    }

    // GET /continue -> { books: [{id, title, author}] }, limited to books in
    // this library that the current ABS user has started but not finished.
    function getContinueList(libId, cb) {
        Communications.makeWebRequest(
            sidecarBase() + "/continue",
            { "lib" => libId, "token" => requestToken() },
            getOptions(),
            cb);
    }

    // Lean group lists for browse-by: /authors, /series, /collections.
    function getGroups(path, libId, cb) {
        Communications.makeWebRequest(
            sidecarBase() + path,
            { "lib" => libId, "token" => requestToken() },
            getOptions(),
            cb);
    }
    function getAuthors(libId, cb)     { getGroups("/authors", libId, cb); }
    function getSeries(libId, cb)      { getGroups("/series", libId, cb); }
    function getCollections(libId, cb) { getGroups("/collections", libId, cb); }

    // GET /files -> { title, author, files:[{ino,duration}], progress } (tiny).
    // progress is the slim server resume state, or null when never started.
    function getFiles(itemId, cb) {
        Communications.makeWebRequest(
            sidecarBase() + "/files",
            { "item" => itemId, "token" => requestToken() },
            getOptions(),
            cb);
    }

    // Bounded podcast discovery: one show, at most five slim episode rows.
    function getPodcastCandidates(showId, limit, order, cb) {
        Communications.makeWebRequest(sidecarBase() + "/podcasts/candidates",
            { "show" => showId, "limit" => limit, "order" => order, "token" => requestToken() },
            getOptions(), cb);
    }

    // One CHUNK of a file as a small AAC chunk in a REAL M4A container (the
    // container is what gives the native player a track duration - see
    // SyncDelegate). fmt=m4a3 requires speed-aware sidecar support; an older
    // sidecar returns 400 instead of silently serving incompatible audio.
    function sidecarChunkUrl(itemId, ino, startSec, endSec, speed) {
        return sidecarBase() + "/transcode?item=" + itemId + "&file=" + ino
            + "&fmt=m4a3&start=" + startSec.toString() + "&end=" + endSec.toString()
            + "&speed=" + PlaybackSpeed.normalize(speed).toString()
            + "&token=" + requestToken();
    }

    // Cover image URL for Communications.makeImageRequest. Image requests
    // cannot send custom headers (no :headers option exists on them), so auth
    // rides in the URL like every other watch-facing sidecar route.
    // CAUTION: that also means an image request CANNOT carry the optional
    // reverse-proxy header, so it would be rejected by a proxy configured per
    // issue #41. Nothing calls this today (cover fetching was removed from the
    // sync path in b35), but anything that revives it must either pass the
    // secret some other way or accept that covers break behind a proxy. `px`
    // bounds what ABS ships over the wire; Garmin Connect Mobile then scales/
    // dithers to the device's actual capability.
    function coverUrl(itemId, px) {
        return sidecarBase() + "/cover?item=" + itemId + "&w=" + px.toString()
            + "&token=" + requestToken();
    }

    function _prop(key) {
        // Properties.getValue throws if the key is undeclared; ours are declared
        // in properties.xml so this is safe, but guard for empty strings.
        var v = Application.Properties.getValue(key);
        if ((v != null) && (v instanceof Lang.String) && (v.length() == 0)) { return null; }
        return v;
    }

    function isConfigured() {
        return (serverUrl() != null) && (authToken() != null);
    }

    // ---- library / item listing -------------------------------------------

    // GET /libraries -> callback(code, data). data.libraries[] each {id,name}.
    function getLibraries(callback) {
        Communications.makeWebRequest(
            sidecarBase() + "/libraries",
            { "token" => requestToken() },
            getOptions(),
            callback);
    }

    // ---- progress sync (two-way) -------------------------------------------

    // WRITE: push a position to ABS via the sidecar (Monkey C has no PATCH; ABS
    // ignores X-HTTP-Method-Override, so the watch POSTs and the sidecar PATCHes
    // with the same token). `lastUpdateSec` is the watch's listen time in epoch
    // SECONDS; the sidecar converts it to ABS's millisecond lastUpdate so
    // cross-device last-write-wins orders correctly - even for an offline listen
    // flushed much later. `cb` receives (code, data): the serialized live
    // dispatcher and the sync flush each pass their own step callback.
    function postProgress(itemId, currentTimeSec, durationSec, lastUpdateSec, isFinished, cb) {
        var params = { "itemId" => itemId, "currentTime" => currentTimeSec };
        if (durationSec != null) { params["duration"] = durationSec; }
        if (lastUpdateSec != null) { params["lastUpdateSec"] = lastUpdateSec; }
        // Only authoritative final-part COMPLETE carries this field. A normal
        // position change below ABS's completion threshold automatically
        // reopens a completed book. Sending explicit false is unsafe on current
        // ABS: its unfinish branch resets currentTime to zero and discards the
        // position supplied in that same PATCH.
        if (isFinished == true) { params["isFinished"] = true; }
        Communications.makeWebRequest(
            sidecarBase() + "/progress?token=" + requestToken(),
            params,
            postOptions(),
            cb);
    }

    // READ: GET the saved position for one book from the sidecar (which reads
    // ABS item detail with ?include=progress). Response is the slim shape
    // { currentTime, duration, lastUpdate, isFinished } in SECONDS, or {} when
    // ABS has no progress for this item. `cb` receives (code, data).
    function getProgress(itemId, cb) {
        Communications.makeWebRequest(
            sidecarBase() + "/progress",
            { "item" => itemId, "token" => requestToken() },
            getOptions(),
            cb);
    }

    // Parse a getProgress() response into
    // [positionSec, lastUpdateSec, isFinished], or null
    // when the book has no server progress (empty {} or missing fields).
    function readProgress(data) {
        if ((data == null) || (data["currentTime"] == null) || (data["lastUpdate"] == null)) {
            return null;
        }
        return [data["currentTime"], data["lastUpdate"], data["isFinished"] == true];
    }

    // ---- on-watch login ----------------------------------------------------

    // Preflight: is this URL actually a WatchShelf sidecar? Its /health
    // returns exactly "ok" (text/plain). Logging into the ABS server's own
    // URL by mistake is otherwise indistinguishable at login time - ABS has
    // its OWN /login that succeeds and returns a token, and every call after
    // that gets an HTML page the watch reports as an opaque -400. Verified
    // end-to-end in the simulator: correct sidecar URL -> library loads;
    // ABS URL -> caught here before credentials are sent.
    function checkHealth(server, cb) {
        Communications.makeWebRequest(
            _noSlash(server) + "/health", null, healthOptions(), cb);
    }

    // /health is text/plain, not JSON, so it needs its own options - but it is
    // also the FIRST request of a login and therefore the first thing a proxy
    // sees. It must carry the header or login preflight fails before the user
    // has any way to discover why.
    function healthOptions() {
        var o = { :method => Communications.HTTP_REQUEST_METHOD_GET,
                  :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_TEXT_PLAIN };
        var h = proxyHeaders();
        if (h != null) { o[:headers] = h; }
        return o;
    }

    function isHealthy(code, data) {
        return (code == 200) && (data instanceof Lang.String) && data.equals("ok");
    }

    function login(server, username, password, cb) {
        Communications.makeWebRequest(
            _noSlash(server) + "/login",
            { "username" => username, "password" => password, "download" => true },
            postOptions(),
            cb);
    }
    // Sign-in with a device code (a Storyteller+ server only): the watch shows
    // a short code, the reader approves it on the server's /device page from
    // their phone, and the watch polls until it gets a token. A server
    // without these routes answers 404 and the watch offers the password.
    function deviceStart(server, cb) {
        Communications.makeWebRequest(
            _noSlash(server) + "/device/start", {}, postOptions(), cb);
    }
    function deviceToken(server, deviceCode, cb) {
        Communications.makeWebRequest(
            _noSlash(server) + "/device/token",
            { "deviceCode" => deviceCode, "download" => true },
            postOptions(),
            cb);
    }
    // The server the sign-in screens start from when none is saved yet. Each
    // build sets it in its strings.
    function defaultServer() {
        return WatchUi.loadResource(Rez.Strings.defaultServer);
    }
    // What the address keyboard opens with: the server in use, else what was
    // typed before a sign-in that never finished, else the build's default.
    function startServer() {
        var v = serverUrl();
        if (v == null) { v = Application.Storage.getValue(Store.TYPED_SERVER); }
        return (v == null) ? defaultServer() : v;
    }
    // Keep a typed address for startServer(), and hand it back ready to use, or
    // null when nothing was typed. The reader only needs the server's name: a
    // whole address rarely fits the system keyboard (see TextEntry), so https://
    // and the build's API path are filled in when they are missing.
    function typedServer(text) {
        if (text == null) { return null; }
        var url = fullServer(text, "https://", apiPath());
        if (url != null) { Application.Storage.setValue(Store.TYPED_SERVER, url); }
        return url;
    }
    // A typed address with what it leaves out: the scheme and the path. Null
    // when there is no server name in it.
    function fullServer(text, scheme, path) {
        if (text.find("://") == null) { text = scheme + text; }
        var at = text.find("://") + 3;
        var host = _noSlash(text.substring(at, text.length()));
        if (host.length() == 0) { return null; }
        text = text.substring(0, at) + host;
        return (host.find("/") == null) ? text + path : text;
    }
    // The other way round, for the keyboard and the menu: only what
    // typedServer() can't fill in. http:// stays, because it isn't the default.
    function shortServer(url) {
        if (url == null) { return ""; }
        var bare = withoutPath(url);
        if (bare != null) { url = bare; }
        if (url.find("https://") == 0) { url = url.substring(8, url.length()); }
        return url;
    }
    // Where the Storyteller+ server keeps the watch API; empty for the sidecar.
    function apiPath() {
        return WatchUi.loadResource(Rez.Strings.apiPath);
    }
    // The address without that path, or null when it doesn't end with it. The
    // sidecar also works with the Storyteller build, and has no such path.
    function withoutPath(url) {
        var path = apiPath();
        url = _noSlash(url);
        var n = url.length() - path.length();
        if ((path.length() == 0) || (n <= 0)
                || !url.substring(n, url.length()).equals(path)) { return null; }
        return url.substring(0, n);
    }
    function saveLogin(server, token) {
        // The token goes to the download address too, so an address that belongs
        // to another server must not outlive the change.
        var old = Application.Storage.getValue(Store.SERVER);
        if ((old != null) && !old.equals(_noSlash(server))) {
            Application.Storage.deleteValue(Store.SYNC_SERVER);
        }
        // Both came with the last sign-in; saveDownload() has the new ones.
        dropDownload();
        Application.Storage.setValue(Store.SERVER, _noSlash(server));
        Application.Storage.setValue(Store.TOKEN, token);
        Application.Storage.deleteValue(Store.TYPED_SERVER);
    }
    function logout() {
        Application.Storage.deleteValue(Store.SERVER);
        Application.Storage.deleteValue(Store.TOKEN);
        Application.Storage.deleteValue(Store.TYPED_SERVER);
        Application.Storage.deleteValue(Store.SYNC_SERVER);
        dropDownload();
    }
    // Drop ONLY the login token, keeping the server URL. Used when ABS reports
    // the session is dead (401): isConfigured() flips false so the login flow
    // restarts, but the user doesn't have to re-type their server URL.
    function clearToken() {
        Application.Storage.deleteValue(Store.TOKEN);
    }
    function _noSlash(url) {
        if ((url != null) && url.length() > 0 && url.substring(url.length() - 1, url.length()).equals("/")) {
            return url.substring(0, url.length() - 1);
        }
        return url;
    }
}

// One app-wide live progress dispatcher. Playback callbacks can arrive faster
// than HTTP responses (especially NOTIFY immediately followed by final
// COMPLETE), and ABS applies PATCHes in arrival order rather than comparing
// lastUpdate. Sending one at a time prevents an older ordinary position from
// landing after isFinished:true and reopening the book. Every callback first
// persists its latest state in Progress; the queue therefore coalesces repeated
// events for a book without losing the newest position. It also spans delegate
// replacement, so stop/start on the same book cannot race two HTTP writes.
module LiveProgress {
    var worker = null;

    function submit(itemId) {
        if (worker == null) { worker = new LiveProgressWorker(); }
        worker.submit(itemId);
    }
}

class LiveProgressWorker {
    // Seconds before the watch re-checks the server for a book it has already
    // exchanged with in this session. See needsPull().
    const PULL_TTL = 300;

    private var mQueue;
    private var mBusy;
    private var mCurId;
    private var mCurTs;
    private var mCurPos;
    private var mCurFinished;
    private var mChecked;   // itemId -> epoch sec of last confirmed exchange

    function initialize() {
        mQueue = [];
        mBusy = false;
        mChecked = {};
    }

    // Record that we have fresh knowledge of the server's state for a book -
    // either we just pulled it, or we just pushed to it successfully.
    function noteChecked(itemId, tsSec) {
        mChecked[itemId] = tsSec;
    }

    // Should this push be preceded by a server pull?
    //
    // The pull exists to stop a STALE resume position clobbering a newer
    // position set on another device. That can only happen on the FIRST
    // exchange for a book, before the watch has established itself as the most
    // recent writer. Afterwards every position in the same listening session is
    // strictly newer AND from this same device, so a pull costs a round trip
    // and learns nothing.
    //
    // That distinction matters because live events are NOT occasional:
    // PLAYBACK_NOTIFY fires every ~15s of playback (see
    // ContentIterator.playbackNotificationThreshold), so an hour of listening is
    // ~240 pushes. Pulling before every one would make it ~480 requests over the
    // phone bridge. With the TTL it is ~12 pulls an hour and the pull that
    // actually protects anything - the first - still happens.
    //
    // The TTL covers the other direction: a long pause during which another
    // device moved on. After PULL_TTL the watch stops assuming it is still the
    // most recent writer.
    function needsPull(itemId, nowSec) {
        var last = mChecked[itemId];
        if (last == null) { return true; }
        // A clock that jumped BACKWARD (manual set, or a firmware time
        // correction) must not pin this false until the TTL elapses in the new
        // frame - re-check instead of trusting arithmetic on a moved clock.
        if (nowSec < last) { return true; }
        return (nowSec - last) >= PULL_TTL;
    }

    function submit(itemId) {
        if (!isQueued(itemId)) { mQueue.add(itemId); }
        drain();
    }

    function isQueued(itemId) {
        for (var i = 0; i < mQueue.size(); ++i) {
            if (mQueue[i].equals(itemId)) { return true; }
        }
        return false;
    }

    function shiftQueue() {
        var itemId = mQueue[0];
        var rest = [];
        for (var i = 1; i < mQueue.size(); ++i) { rest.add(mQueue[i]); }
        mQueue = rest;
        return itemId;
    }

    function duration(itemId) {
        var meta = BookStore.get(itemId);
        if ((meta == null) || (meta["durs"] == null)) { return null; }
        var total = 0;
        var durs = meta["durs"];
        for (var i = 0; i < durs.size(); ++i) { total += durs[i]; }
        return (total > 0) ? total : null;
    }

    function drain() {
        if (mBusy) { return; }
        while (mQueue.size() > 0) {
            mCurId = shiftQueue();
            var e = Progress.get(mCurId);
            if ((e == null) || !e[2]) { continue; }
            mBusy = true;
            // Pull-before-push, same as ProgressSync: a live position event is
            // stamped with the watch's OWN clock, which is always "now" - so a
            // blind post here would beat a slightly-earlier-but-further-along
            // write from another device on every single resume, not just a
            // genuine race. Merge against the server's current value first and
            // only push if this book is still dirty afterward (i.e. the local
            // write is a real, further-along position - not a stale resume).
            // Throttled - see needsPull().
            if (needsPull(mCurId, Progress.nowSec())) {
                AbsApi.getProgress(mCurId, method(:onPullDone));
            } else {
                pushCurrent();
            }
            return;
        }
    }

    function onPullDone(code, data) {
        if (code == 200) {
            // Only a SUCCESSFUL pull counts as fresh knowledge; a failed one
            // must not suppress the next attempt for a whole TTL.
            noteChecked(mCurId, Progress.nowSec());
            var pr = AbsApi.readProgress(data); // [posSec, tsSec, finished] or null
            if (pr != null) {
                var finished = (pr.size() > 2) ? pr[2] : null;
                Progress.mergeServer(mCurId, pr[0], pr[1], finished);
            }
        }
        var e = Progress.get(mCurId);
        if ((e == null) || !e[2]) {
            // The pull already caught this book up to (or past) the server -
            // nothing left to push.
            mBusy = false;
            drain();
            return;
        }
        pushCurrent();
    }

    // Send the book's current local state. Split out of onPullDone so the
    // throttled path can reach it without a pull.
    function pushCurrent() {
        var e = Progress.get(mCurId);
        if (e == null) { mBusy = false; drain(); return; }
        mCurPos = e[0];
        mCurTs = e[1];
        mCurFinished = Progress.entryFinished(e);
        AbsApi.postProgress(mCurId, mCurPos, duration(mCurId), mCurTs,
            mCurFinished ? true : null, method(:onResponse));
    }

    function onResponse(code, data) {
        if (code == 200) {
            // A successful push makes the watch the most recent writer, which
            // is exactly the state needsPull() may skip a pull for.
            noteChecked(mCurId, Progress.nowSec());
            // Exact-match guard leaves a newer queued callback dirty.
            Progress.markClean(mCurId, mCurTs, mCurPos, mCurFinished);
        } else {
            // Do not spin on a failed request. The persisted dirty state is
            // retried by a later playback event or the next explicit sync.
            System.println("ABS progress update failed: " + code);
        }
        mBusy = false;
        drain();
    }
}
