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
    private var mMessage;
    private var mTimer;

    function initialize() {
        View.initialize();
        mState = 0;
        mCreds = new LoginCreds();
        var s = AbsApi.serverUrl();
        mCreds.server = (s == null) ? AbsApi.defaultServer() : s;
        mMessage = "";
        mTimer = null;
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
        if (code == 200 && (data instanceof Toybox.Lang.String) && data.equals("ok")) {
            AbsApi.login(mCreds.server, mCreds.username, mCreds.password, method(:onLogin));
        } else {
            mState = 99;
            mMessage = Errors.message(Rez.Strings.errNotWatchShelf, code);
            WatchUi.requestUpdate();
        }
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
        var initial = "";
        if (mState == 0) { initial = mCreds.server; }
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

    // Called by a FieldDelegate when a field is confirmed.
    function setField(field, text) {
        if (field == 0) { mCreds.server = text; }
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
            WatchUi.switchToView(new LibraryView(), new LibraryViewDelegate(), WatchUi.SLIDE_LEFT);
        } else {
            mState = 99;
            mMessage = Errors.message(Rez.Strings.loginFailed, code);
            WatchUi.requestUpdate();
        }
    }
}

// Sign-in with a device code: nothing to type on the watch. It asks the server
// for a code, shows it with the address of the server's /device page, and
// polls every few seconds until the reader approves it there (signed in on
// their phone). A server that doesn't offer codes, or can't be reached, leaves
// an error on screen; Start then opens the typed sign-in, which also lets the
// reader change the server address.
class CodeLoginView extends WatchUi.View {
    private var mServer;
    private var mDeviceCode;
    private var mCode;
    private var mUrl;
    private var mMessage;
    private var mTimer;
    private var mBusy;
    private var mDone;

    function initialize() {
        View.initialize();
        var s = AbsApi.serverUrl();
        mServer = (s == null) ? AbsApi.defaultServer() : s;
        mDeviceCode = null;
        mCode = null;
        mUrl = null;
        mMessage = WatchUi.loadResource(Rez.Strings.codeGetting);
        mTimer = null;
        mBusy = false;
        mDone = false;
    }

    function onShow() {
        if (mDone || (mTimer != null)) { return; }
        if (mDeviceCode == null) {
            requestCode();
        } else {
            startPolling(5);
        }
    }

    function onHide() { stopTimer(); }

    function requestCode() {
        mBusy = true;
        AbsApi.deviceStart(mServer, method(:onStart));
    }

    function onStart(code, data) {
        mBusy = false;
        if ((code == 200) && (data != null) && (data["deviceCode"] != null)
                && (data["code"] != null)) {
            mDeviceCode = data["deviceCode"];
            mCode = data["code"];
            mUrl = shortUrl(data["url"]);
            mMessage = null;
            WatchUi.requestUpdate();
            var interval = data["interval"];
            startPolling((interval == null) ? 5 : interval);
        } else {
            fail(Rez.Strings.codeUnavailable, code);
        }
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
        if (mDone) { return; }
        var status = (data != null) ? data["status"] : null;
        if ((code == 200) && "approved".equals(status) && (data["user"] != null)
                && (data["user"]["token"] != null)) {
            mDone = true;
            stopTimer();
            AbsApi.saveLogin(mServer, data["user"]["token"]);
            WatchUi.switchToView(new LibraryView(), new LibraryViewDelegate(), WatchUi.SLIDE_LEFT);
            return;
        }
        if ((code == 200) && "pending".equals(status)) { return; }
        if ((code == 200) && "expired".equals(status)) {
            // Codes last 15 minutes: quietly get a fresh one.
            stopTimer();
            mDeviceCode = null;
            mCode = null;
            mMessage = WatchUi.loadResource(Rez.Strings.codeGetting);
            WatchUi.requestUpdate();
            requestCode();
            return;
        }
        if ((code == 200) && "denied".equals(status)) {
            fail(Rez.Strings.codeDenied, code);
            return;
        }
        // A dropped connection between polls is common through the phone:
        // keep polling rather than give up on the first miss.
    }

    function fail(rezId, code) {
        stopTimer();
        mDeviceCode = null;
        mCode = null;
        mMessage = Errors.message(rezId, code);
        WatchUi.requestUpdate();
    }

    // True once the code screen has given up, so Start can offer typing.
    function failed() { return (mMessage != null) && !mBusy && (mDeviceCode == null); }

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

    function onUpdate(dc) {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        var w = dc.getWidth();
        var h = dc.getHeight();
        if (mCode == null) {
            dc.drawText(w / 2, h / 2, Graphics.FONT_SMALL, mMessage,
                Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            return;
        }
        var just = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        dc.drawText(w / 2, h * 22 / 100, Graphics.FONT_XTINY,
            WatchUi.loadResource(Rez.Strings.codeOpen), just);
        dc.drawText(w / 2, h * 36 / 100, Graphics.FONT_XTINY, mUrl, just);
        dc.drawText(w / 2, h * 50 / 100, Graphics.FONT_XTINY,
            WatchUi.loadResource(Rez.Strings.codeEnter), just);
        dc.drawText(w / 2, h * 66 / 100, Graphics.FONT_MEDIUM, mCode, just);
    }

    // Read-only test seams - see ContentIterator for why these exist.
    function server() { return mServer; }
    function code() { return mCode; }
    function url() { return mUrl; }
}

class CodeLoginDelegate extends WatchUi.BehaviorDelegate {
    private var mView;

    function initialize(view) {
        BehaviorDelegate.initialize();
        mView = view;
    }

    // After an error, Start opens the typed sign-in (server address first).
    function onSelect() {
        if (mView.failed()) {
            Login.startTyping();
            return true;
        }
        return false;
    }

    function onBack() {
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
        return true;
    }
}
