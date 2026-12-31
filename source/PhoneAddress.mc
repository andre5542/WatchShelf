using Toybox.Application;
using Toybox.Communications;
using Toybox.Lang;
using Toybox.Timer;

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
    function startSync() {
        if (pending != null) { return; }
        if (!AbsApi.asksPhone()) { Communications.startSync(); return; }
        pending = new PhoneAddressRequest();
        pending.send();
    }
}

class PhoneAddressRequest {
    private var mTimer = null;

    function initialize() { }

    function send() {
        mTimer = new Timer.Timer();
        mTimer.start(method(:finish), PhoneAddress.WAIT_MS, false);
        // No proxy header: this goes to the phone, not to the server.
        Communications.makeWebRequest(PhoneAddress.URL, AbsApi.phoneQuestion(),
            { :method => Communications.HTTP_REQUEST_METHOD_GET,
              :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON },
            method(:onAnswer));
    }

    // Without an answer (an older Storyteller+, or the relay is off) the last
    // address stays, and the sync starts all the same.
    function onAnswer(code, data) {
        if (PhoneAddress.pending != self) { return; }
        if ((code == 200) && (data instanceof Lang.Dictionary)) {
            AbsApi.savePhoneServer(data["url"]);
        }
        finish();
    }

    function finish() {
        if (PhoneAddress.pending != self) { return; }
        PhoneAddress.pending = null;
        if (mTimer != null) { mTimer.stop(); mTimer = null; }
        Communications.startSync();
    }
}
