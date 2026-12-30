using Toybox.Communications;
using Toybox.Graphics;
using Toybox.Timer;
using Toybox.WatchUi;

// On-watch login. For each field we show a label ("WatchShelf URL", "Username",
// "Password") for ~1s, then auto-open the keyboard for it - so the user knows
// what they're typing without an extra button press. Each field's value is
// recorded when the keyboard closes; LoginView.onShow then shows the next field.
//
// We must NOT push the next keyboard from inside onTextEntered: returning true
// there makes the system pop the TOP view, which would be the keyboard we just
// pushed ("checkmark does nothing"). So the keyboard is opened from a timer
// callback AFTER the previous one has closed.
//
// WHICH keyboard is TextEntry's problem, not ours: WatchUi.TextPicker does not
// exist on vivoactive4/4s or venu/venud, where constructing it used to kill
// this flow outright (issue #48). TextEntry.open() picks the system keyboard
// or its own character wheel and calls back into setField/cancelFlow either
// way, so the state machine below is identical on every device.

class LoginCreds {
    var server; var username; var password;
    function initialize() { server = ""; username = ""; password = ""; }
}

module Login {
    function start() {
        // Login replaces the screen that requested it. Keeping that stale
        // loading/error screen underneath made Browse require an extra Back.
        if (hasCodeSignIn()) {
            startCode();
            return;
        }
        startTyping();
    }
    function startTyping() {
        WatchUi.switchToView(new LoginView(), new LibraryViewDelegate(), WatchUi.SLIDE_LEFT);
    }
    // The typed sign-in with the address already known: username comes next.
    function startPassword(server) {
        var view = new LoginView();
        view.useServer(server);
        WatchUi.switchToView(view, new LibraryViewDelegate(), WatchUi.SLIDE_LEFT);
    }
    function startCode() {
        var view = new CodeLoginView();
        WatchUi.switchToView(view, new CodeLoginDelegate(view), WatchUi.SLIDE_LEFT);
    }
    // Only the Storyteller build offers sign-in with a code: its strings give
    // the menu entry a name, the Audiobookshelf build leaves it empty.
    function hasCodeSignIn() {
        var label = WatchUi.loadResource(Rez.Strings.setupCode);
        return (label != null) && (label.length() > 0);
    }
    // ABS reported our session dead (401). Drop the stale token (keep the server
    // URL) and restart login, so a data screen recovers cleanly instead of
    // dead-ending on "Could not load..." or a -300 hang. This is the one action
    // that actually fixes an expired session, surfaced automatically.
    function reauth() {
        AbsApi.clearToken();
        start();
    }
}

class LoginView extends WatchUi.View {
    private var mState;   // 0 server, 1 username, 2 password, 3 submit, 4 waiting, 99 error
    private var mCreds;
    private var mPart;    // text that filled the keyboard, to finish on the wheel
    private var mBare;    // address being tried without the API path, or null
    private var mMessage;
    private var mTimer;

    function initialize() {
        View.initialize();
        mState = 0;
        mCreds = new LoginCreds();
        mCreds.server = AbsApi.startServer();
        mPart = null;
        mBare = null;
        mMessage = "";
        mTimer = null;
    }

    // Skip the address field: it was already entered for a sign-in code.
    function useServer(server) {
        mCreds.server = server;
        mState = 1;
    }

    // Runs on first show and each time a keyboard closes.
    function onShow() {
        if (mState <= 2) {
            mMessage = labelFor(mState);
            WatchUi.requestUpdate();
            mTimer = new Timer.Timer();
            mTimer.start(method(:openField), 900, false);   // show label, then open keyboard
        } else if (mState == 3) {
            mState = 4;
            mMessage = WatchUi.loadResource(Rez.Strings.loggingIn);
            WatchUi.requestUpdate();
            // Preflight the URL before sending credentials anywhere: ABS's own
            // /login would happily accept them and return a token, and the
            // mistake would only surface later as an opaque -400. /health
            // answering exactly "ok" is the sidecar's fingerprint.
            AbsApi.checkHealth(mCreds.server, method(:onHealth));
        }
        // state 4 (waiting) / 99 (error): message already set, do nothing.
    }

    function onHealth(code, data) {
        if (AbsApi.isHealthy(code, data)) {
            if (mBare != null) { mCreds.server = mBare; }
            AbsApi.login(mCreds.server, mCreds.username, mCreds.password, method(:onLogin));
            return;
        }
        // A sidecar answers at the bare address, without the API path.
        if ((mBare == null) && Errors.answered(code)) {
            mBare = AbsApi.withoutPath(mCreds.server);
            if (mBare != null) {
                AbsApi.checkHealth(mBare, method(:onHealth));
                return;
            }
        }
        mState = 99;
        mMessage = Errors.address(mCreds.server, code);
        WatchUi.requestUpdate();
    }

    function onHide() {
        if (mTimer != null) { mTimer.stop(); mTimer = null; }
    }

    function labelFor(state) {
        if (state == 0) { return WatchUi.loadResource(Rez.Strings.fieldServer); }
        if (state == 1) { return WatchUi.loadResource(Rez.Strings.fieldUser); }
        return WatchUi.loadResource(Rez.Strings.fieldPass);
    }

    // Timer callback: open text entry for the current field. The password
    // deliberately starts EMPTY and masked - it is never seeded from storage
    // (only the token is kept) and must not be shown back on screen.
    function openField() {
        mTimer = null;
        if (mState > 2) { return; }
        if (mPart != null) {
            TextEntry.openMore(self, mState, mPart, mState == 2);
            return;
        }
        var initial = "";
        if (mState == 0) { initial = AbsApi.shortServer(mCreds.server); }
        else if (mState == 1) { initial = mCreds.username; }
        TextEntry.open(self, mState, initial, labelFor(mState), mState == 2);
    }

    function onUpdate(dc) {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.drawText(dc.getWidth() / 2, dc.getHeight() / 2, Graphics.FONT_SMALL,
            mMessage, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // Read-only test seams - see ContentIterator for why these exist.
    function state() { return mState; }
    function creds() { return mCreds; }

    // The keyboard was full, so the text may be cut short: ask for the rest.
    function fieldFull(field, text) { mPart = text; }

    // Called by a FieldDelegate when a field is confirmed.
    function setField(field, text) {
        mPart = null;
        if (field == 0) {
            var server = AbsApi.typedServer(text);
            if (server == null) { return; }   // nothing typed: ask again
            mCreds.server = server;
        }
        else if (field == 1) { mCreds.username = text; }
        else if (field == 2) { mCreds.password = text; }
        mState = field + 1;
    }

    function cancelFlow() {
        mState = 99;
        mMessage = WatchUi.loadResource(Rez.Strings.logIn);
        WatchUi.requestUpdate();
    }

    function onLogin(code, data) {
        if (code == 200 && data != null && data["user"] != null && data["user"]["token"] != null) {
            AbsApi.saveLogin(mCreds.server, data["user"]["token"]);
            AbsApi.saveDownload(data["download"]);
            WatchUi.switchToView(new LibraryView(), new LibraryViewDelegate(), WatchUi.SLIDE_LEFT);
        } else {
            mState = 99;
            mMessage = Errors.message(Rez.Strings.loginFailed, code);
            WatchUi.requestUpdate();
        }
    }
}

// Where CodeLoginView stands.
module CodeState {
    enum {
        ASK,        // type the server address
        GET,        // ask the server for a code
        CODE,       // code on screen, polling
        FAILED,     // error on screen, Start opens the options
        PASSWORD,   // leaving for the typed sign-in
        CANCELLED,  // leaving for the set-up menu
        DONE        // signed in, leaving for the library
    }
}

// Sign-in with a device code: it asks the server for a code, shows it with the
// address of the server's /device page, and polls every few seconds until the
// reader approves it there (signed in on their phone).
//
// The code comes FROM the server, so the one thing it needs is an address. A
// store install can have it from phone settings; a cable install has none, so
// the view first opens the keyboard for it. Username and password are never
// needed on this path. When no code comes, Start opens CodeOptionsMenu: try
// again, correct the address, or sign in with a password instead.
class CodeLoginView extends WatchUi.View {
    private var mState;
    private var mServer;
    private var mPart;      // address that filled the keyboard, to finish on the wheel
    private var mDeviceCode;
    private var mCode;
    private var mUrl;
    private var mMessage;
    private var mTimer;
    private var mBusy;
    private var mHidden;
    private var mError;     // the last failure, null before the first one
    private var mNoCodes;   // the server answered, but has no code sign-in

    function initialize() {
        View.initialize();
        mState = (AbsApi.serverUrl() == null) ? CodeState.ASK : CodeState.GET;
        mServer = AbsApi.startServer();
        mPart = null;
        mDeviceCode = null;
        mCode = null;
        mUrl = null;
        mMessage = "";
        mTimer = null;
        mBusy = false;
        mHidden = false;
        mError = null;
        mNoCodes = false;
    }

    // Runs on first show and each time the keyboard or the options close.
    function onShow() {
        mHidden = false;
        if (mTimer != null) { return; }
        if (mState == CodeState.ASK) {
            // Same rhythm as LoginView: name the field, then open the keyboard.
            mMessage = WatchUi.loadResource(Rez.Strings.fieldServer);
            WatchUi.requestUpdate();
            later(method(:openKeyboard), 900);
        } else if (mState == CodeState.GET) {
            requestCode();
        } else if (mState == CodeState.CODE) {
            startPolling(5);
        } else if (mState != CodeState.FAILED) {
            // Leave from a timer: replacing a view from inside onShow is a
            // re-entrant UI operation that can lock the UI thread.
            later(method(:leave), 100);
        }
    }

    function onHide() {
        mHidden = true;
        stopTimer();
    }

    function later(callback, ms) {
        stopTimer();
        mTimer = new Timer.Timer();
        mTimer.start(callback, ms, false);
    }

    function leave() {
        mTimer = null;
        if (mState == CodeState.DONE) {
            WatchUi.switchToView(new LibraryView(), new LibraryViewDelegate(), WatchUi.SLIDE_LEFT);
        } else if (mState == CodeState.PASSWORD) {
            Login.startPassword(mServer);
        } else if (mState == CodeState.CANCELLED) {
            Setup.reopen();
        }
    }

    function openKeyboard() {
        mTimer = null;
        if (mPart != null) {
            TextEntry.openMore(self, 0, mPart, false);
            return;
        }
        TextEntry.open(self, 0, AbsApi.shortServer(mServer),
            WatchUi.loadResource(Rez.Strings.fieldServer), false);
    }

    // TextEntry callbacks - same contract LoginView implements. onShow runs
    // next, once the keyboard has closed, and acts on the new state.
    function setField(field, text) {
        mPart = null;
        var server = AbsApi.typedServer(text);
        if (server == null) { return; }   // nothing typed: ask again
        mServer = server;
        mState = CodeState.GET;
    }
    // The keyboard was full, so the address may be cut short: ask for the rest.
    function fieldFull(field, text) { mPart = text; }
    // One step back: to the error whose address was being corrected, or to the
    // set-up menu when this was the first question.
    function cancelFlow() {
        mPart = null;
        if (mError == null) { mState = CodeState.CANCELLED; return; }
        mState = CodeState.FAILED;
        mMessage = mError;
    }

    // What CodeOptionsMenu offers. Each only sets the state; onShow does the
    // work when the menu closes.
    function retry()       { mState = CodeState.GET; }
    function editServer()  { mState = CodeState.ASK; }
    function usePassword() { mState = CodeState.PASSWORD; }

    function requestCode() {
        mMessage = WatchUi.loadResource(Rez.Strings.codeGetting);
        WatchUi.requestUpdate();
        if (mBusy) { return; }
        mBusy = true;
        mNoCodes = false;
        AbsApi.deviceStart(mServer, method(:onStart));
    }

    function onStart(code, data) {
        mBusy = false;
        // Covered or left while the request was out: onShow asks again.
        if (mHidden) { return; }
        if ((code == 200) && (data != null) && (data["deviceCode"] != null)
                && (data["code"] != null)) {
            mState = CodeState.CODE;
            mDeviceCode = data["deviceCode"];
            mCode = data["code"];
            mUrl = shortUrl(data["url"]);
            WatchUi.requestUpdate();
            var interval = data["interval"];
            startPolling((interval == null) ? 5 : interval);
        } else if ((code == 404) || (code == 405) || (code == -400)) {
            // Something answered, but not with a code. Either the address is
            // wrong or the server is a helper without code sign-in. /health
            // tells the two apart.
            mBusy = true;
            AbsApi.checkHealth(mServer, method(:onHealth));
        } else if (code == 200) {
            fail(Errors.message(Rez.Strings.codeUnavailable, code));
        } else {
            fail(Errors.address(mServer, code));
        }
    }

    function onHealth(code, data) {
        mBusy = false;
        if (mHidden) { return; }
        var bare = AbsApi.withoutPath(mServer);
        if (AbsApi.isHealthy(code, data)) {
            noCodesHere();
        } else if (Errors.answered(code) && (bare != null)) {
            // A helper answers at the bare address, without the API path.
            mBusy = true;
            AbsApi.checkHealth(bare, method(:onBareHealth));
        } else {
            fail(Errors.address(mServer, code));
        }
    }

    function onBareHealth(code, data) {
        mBusy = false;
        if (mHidden) { return; }
        if (AbsApi.isHealthy(code, data)) {
            mServer = AbsApi.withoutPath(mServer);
            noCodesHere();
        } else {
            fail(Errors.address(mServer, code));
        }
    }

    function noCodesHere() {
        mNoCodes = true;
        fail(WatchUi.loadResource(Rez.Strings.codeNotOffered));
    }

    function startPolling(seconds) {
        stopTimer();
        if (seconds < 2) { seconds = 2; }
        mTimer = new Timer.Timer();
        mTimer.start(method(:poll), seconds * 1000, true);
    }

    function poll() {
        if (mBusy || (mDeviceCode == null)) { return; }
        mBusy = true;
        AbsApi.deviceToken(mServer, mDeviceCode, method(:onToken));
    }

    function onToken(code, data) {
        mBusy = false;
        if (mState != CodeState.CODE) { return; }
        var status = (data != null) ? data["status"] : null;
        if ((code == 200) && "approved".equals(status) && (data["user"] != null)
                && (data["user"]["token"] != null)) {
            stopTimer();
            mState = CodeState.DONE;
            AbsApi.saveLogin(mServer, data["user"]["token"]);
            AbsApi.saveDownload(data["download"]);
            // Covered: onShow leaves instead, so this never replaces the view
            // that is on top.
            if (!mHidden) { leave(); }
            return;
        }
        if ((code == 200) && "pending".equals(status)) { return; }
        if ((code == 200) && "expired".equals(status)) {
            // Codes last 15 minutes: quietly get a fresh one.
            stopTimer();
            mDeviceCode = null;
            mCode = null;
            mState = CodeState.GET;
            if (!mHidden) { requestCode(); }
            return;
        }
        if ((code == 200) && "denied".equals(status)) {
            fail(WatchUi.loadResource(Rez.Strings.codeDenied));
            return;
        }
        // A dropped connection between polls is common through the phone:
        // keep polling rather than give up on the first miss.
    }

    function fail(message) {
        stopTimer();
        mState = CodeState.FAILED;
        mDeviceCode = null;
        mCode = null;
        mMessage = message;
        mError = message;
        WatchUi.requestUpdate();
    }

    // True once the code screen has given up, so Start can offer the options.
    function failed() { return mState == CodeState.FAILED; }

    function stopTimer() {
        if (mTimer != null) { mTimer.stop(); mTimer = null; }
    }

    // "http://storyteller.local:8001/device" -> "storyteller.local:8001/device":
    // the scheme only costs width on a round screen.
    function shortUrl(url) {
        if (url == null) { return ""; }
        var i = url.find("://");
        return (i == null) ? url : url.substring(i + 3, url.length());
    }

    // A long server name doesn't fit one line, and it has to be read to be
    // opened: break it after the last dot or slash that fits.
    function twoLines(dc, text, width) {
        if (dc.getTextWidthInPixels(text, Graphics.FONT_XTINY) <= width) { return text; }
        for (var i = text.length() - 1; i > 0; --i) {
            var c = text.substring(i - 1, i);
            if ((c.equals(".") || c.equals("/")) && (dc.getTextWidthInPixels(
                    text.substring(0, i), Graphics.FONT_XTINY) <= width)) {
                return text.substring(0, i) + "\n" + text.substring(i, text.length());
            }
        }
        return text;
    }

    function onUpdate(dc) {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        var w = dc.getWidth();
        var h = dc.getHeight();
        var just = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        if (mState != CodeState.CODE) {
            dc.drawText(w / 2, h / 2, Graphics.FONT_SMALL, mMessage, just);
            if (mState == CodeState.FAILED) {
                dc.drawText(w / 2, h * 86 / 100, Graphics.FONT_XTINY,
                    WatchUi.loadResource(Rez.Strings.codeOptions), just);
            }
            return;
        }
        dc.drawText(w / 2, h * 20 / 100, Graphics.FONT_XTINY,
            WatchUi.loadResource(Rez.Strings.codeOpen), just);
        dc.drawText(w / 2, h * 36 / 100, Graphics.FONT_XTINY,
            twoLines(dc, mUrl, w * 88 / 100), just);
        dc.drawText(w / 2, h * 52 / 100, Graphics.FONT_XTINY,
            WatchUi.loadResource(Rez.Strings.codeEnter), just);
        dc.drawText(w / 2, h * 66 / 100, Graphics.FONT_MEDIUM, mCode, just);
    }

    // Read-only test seams - see ContentIterator for why these exist.
    function state() { return mState; }
    function server() { return mServer; }
    function code() { return mCode; }
    function url() { return mUrl; }
    function noCodes() { return mNoCodes; }
}

class CodeLoginDelegate extends WatchUi.BehaviorDelegate {
    private var mView;

    function initialize(view) {
        BehaviorDelegate.initialize();
        mView = view;
    }

    // After an error, Start opens the ways on from it.
    function onSelect() {
        if (mView.failed()) {
            WatchUi.pushView(new CodeOptionsMenu(mView), new CodeOptionsDelegate(mView),
                WatchUi.SLIDE_LEFT);
            return true;
        }
        return false;
    }

    // One step back: to the set-up menu while nothing is set up yet, else to
    // the screen that asked for the sign-in.
    function onBack() {
        if (Setup.isUnconfigured()) {
            Setup.reopen();
        } else {
            WatchUi.popView(WatchUi.SLIDE_RIGHT);
        }
        return true;
    }
}

// What to do when no code came. A server without code sign-in won't grow one,
// so there the password comes first and "Try again" is left out.
class CodeOptionsMenu extends WatchUi.Menu2 {
    function initialize(view) {
        Menu2.initialize({ :title => WatchUi.loadResource(Rez.Strings.logIn) });
        if (view.noCodes()) {
            add(Rez.Strings.codePassword, null, "password");
        } else {
            add(Rez.Strings.codeRetry, null, "retry");
        }
        add(Rez.Strings.codeAddress, AbsApi.shortServer(view.server()), "address");
        if (!view.noCodes()) {
            add(Rez.Strings.codePassword, null, "password");
        }
    }

    function add(rezId, subLabel, id) {
        addItem(new WatchUi.MenuItem(WatchUi.loadResource(rezId), subLabel, id, null));
    }
}

class CodeOptionsDelegate extends WatchUi.Menu2InputDelegate {
    private var mView;

    function initialize(view) {
        Menu2InputDelegate.initialize();
        mView = view;
    }

    function onSelect(item) {
        var id = item.getId();
        if (id.equals("retry")) { mView.retry(); }
        else if (id.equals("address")) { mView.editServer(); }
        else { mView.usePassword(); }
        // The code view's onShow carries on from here.
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
    }

    function onBack() {
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
    }
}
