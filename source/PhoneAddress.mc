using Toybox.Application;
using Toybox.Communications;
using Toybox.Lang;
using Toybox.Timer;
using Toybox.WatchUi;

// Where to download from, asked of the phone just before a sync.
//
// The watch reaches Storyteller+ on the phone at 127.0.0.1, but only while it
// is connected to the phone. A sync runs on the watch's own Wi-Fi, where
// 127.0.0.1 is the watch and .local names don't resolve. The phone can look
// around, so it answers with an address that works from there: its hotspot, the
// server at home, or itself on the same Wi-Fi.
//
// A sync that the system starts by itself can't ask, and uses the last answer.
module PhoneAddress {
    // Storyteller+ listens here, for this phone only (watchaddr.go).
    const URL = "http://127.0.0.1:8011/watch/download-address";
    // The phone needs up to about 5 s to try the addresses it knows.
    const WAIT_MS = 9000;
    var pending = null;

    // Use this in place of Communications.startSync() when the user starts it.
    // False when it says at once why no sync can start.
    function startSync() {
        if (pending != null) { return true; }
        if (!AbsApi.asksPhone()) { return begin(); }
        pending = new PhoneAddressRequest();
        pending.send();
        return true;
    }

    // Start the sync, or say what is missing. Without an address each request
    // would go to the watch itself, and all it could report is "failed (0)".
    function begin() {
        var problem = AbsApi.syncProblem();
        if (problem == null) { Communications.startSync(); return true; }
        Application.Storage.deleteValue(Store.FORCE_SYNC);
        Application.Storage.setValue(Store.LAST_SYNC_ERROR, problem);
        WatchUi.pushView(new ErrorView(problem), new ErrorViewDelegate(), WatchUi.SLIDE_LEFT);
        return false;
    }
}

class PhoneAddressRequest {
    private var mTimer = null;

    function initialize() { }

    function send() {
        mTimer = new Timer.Timer();
        mTimer.start(method(:onTimeout), PhoneAddress.WAIT_MS, false);
        // No proxy header: this goes to the phone, not to the server.
        Communications.makeWebRequest(PhoneAddress.URL, AbsApi.phoneQuestion(),
            { :method => Communications.HTTP_REQUEST_METHOD_GET,
              :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON },
            method(:onAnswer));
    }

    // Without an answer (an older Storyteller+, or the relay is off) the last
    // address stays, and the sync starts all the same if there is one.
    function onAnswer(code, data) {
        if (PhoneAddress.pending != self) { return; }
        var found = (code == 200) && (data instanceof Lang.Dictionary)
            && AbsApi.savePhoneServer(data["url"]);
        finish(found ? null : code);
    }

    function onTimeout() { finish(0); }

    function finish(note) {
        if (PhoneAddress.pending != self) { return; }
        if (note == null) { Application.Storage.deleteValue(Store.PHONE_NOTE); }
        else { Application.Storage.setValue(Store.PHONE_NOTE, note); }
        PhoneAddress.pending = null;
        if (mTimer != null) { mTimer.stop(); mTimer = null; }
        PhoneAddress.begin();
    }
}
