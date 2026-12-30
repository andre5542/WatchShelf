using Toybox.Application;
using Toybox.Test;

// The first-run chooser exists because typing a login on the character wheel
// costs ~359 button presses, while Garmin Connect settings cost none. These
// pin WHEN it is offered - showing it to someone who is only re-authenticating
// would be noise, and hiding it from a first-time user wastes the whole point.

(:test)
function setupOfferedOnlyWhenNothingIsConfigured(logger) {
    var srv = Application.Storage.getValue(Store.SERVER);
    var tok = Application.Storage.getValue(Store.TOKEN);
    Application.Storage.deleteValue(Store.SERVER);
    Application.Storage.deleteValue(Store.TOKEN);

    // Nothing at all: the phone route is worth offering.
    Test.assertMessage(Setup.isUnconfigured(), "a fresh watch gets the chooser");

    // A known server with a dead token is a RE-login: the URL is retained, so
    // only the short fields remain and the chooser would just be in the way.
    Application.Storage.setValue(Store.SERVER, "https://shelf.example.com");
    Test.assertMessage(!Setup.isUnconfigured(), "re-login skips the chooser");
    Test.assertMessage(!AbsApi.isConfigured(), "but it is still not usable yet");

    Application.Storage.deleteValue(Store.SERVER);
    if (srv != null) { Application.Storage.setValue(Store.SERVER, srv); }
    if (tok != null) { Application.Storage.setValue(Store.TOKEN, tok); }
    logger.debug("chooser appears on a fresh watch, not on a re-login");
    return true;
}

// The claim the chooser is built on: phone settings alone fully configure the
// app, so a store user need never touch the wheel. If this stopped being true
// the chooser would be sending people down a dead end.
(:test)
function phoneSettingsAloneFullyConfigure(logger) {
    var srv = Application.Storage.getValue(Store.SERVER);
    var tok = Application.Storage.getValue(Store.TOKEN);
    Application.Storage.deleteValue(Store.SERVER);
    Application.Storage.deleteValue(Store.TOKEN);
    Test.assertMessage(!AbsApi.isConfigured(), "nothing on the watch");

    // Properties are what Garmin Connect writes. Setting BOTH must be enough.
    Application.Properties.setValue(Settings.SERVER_URL, "https://shelf.example.com");
    Application.Properties.setValue(Settings.API_KEY, "abs-api-key");
    Test.assertEqual(AbsApi.serverUrl(), "https://shelf.example.com");
    Test.assertEqual(AbsApi.authToken(), "abs-api-key");
    Test.assertMessage(AbsApi.isConfigured(), "phone settings alone must suffice");

    // An on-watch login still wins when present - it is the fresher intent.
    Application.Storage.setValue(Store.SERVER, "https://watch.example.com");
    Test.assertEqual(AbsApi.serverUrl(), "https://watch.example.com");

    Application.Properties.setValue(Settings.SERVER_URL, "");
    Application.Properties.setValue(Settings.API_KEY, "");
    Application.Storage.deleteValue(Store.SERVER);
    Application.Storage.deleteValue(Store.TOKEN);
    if (srv != null) { Application.Storage.setValue(Store.SERVER, srv); }
    if (tok != null) { Application.Storage.setValue(Store.TOKEN, tok); }
    logger.debug("phone settings alone configure the app; on-watch login wins over them");
    return true;
}

// Sign-in with a device code: with nothing saved, both sign-in screens start
// from the build's default server, and the code screen drops the scheme from
// the address it shows so it fits a round screen.
(:test)
function codeSignInStartsFromTheDefaultServer(logger) {
    var srv = Application.Storage.getValue(Store.SERVER);
    var tok = Application.Storage.getValue(Store.TOKEN);
    AbsApi.logout();
    Application.Properties.setValue(Settings.SERVER_URL, "");
    var code = new CodeLoginView();
    Test.assertEqual(code.server(), AbsApi.defaultServer());
    Test.assertEqual(new LoginView().creds().server, AbsApi.defaultServer());
    Test.assertEqual(code.shortUrl("http://storyteller.local:8001/device"),
        "storyteller.local:8001/device");
    Test.assertEqual(code.shortUrl("example.com/device"), "example.com/device");
    Test.assertEqual(code.shortUrl(null), "");
    logger.debug("code sign-in uses the default server: " + code.server());
    if (srv != null) { Application.Storage.setValue(Store.SERVER, srv); }
    if (tok != null) { Application.Storage.setValue(Store.TOKEN, tok); }
    return true;
}

// ---------------------------------------------------------------------------
// First sign-in with a code. A cable install has no address from the phone, and
// the code comes from the server, so the view asks for the address and nothing
// else. These drive it through the same callbacks the keyboard and the web
// requests use, without a server.
// ---------------------------------------------------------------------------

// A watch with no login and no phone settings. Pass what clear() returns to
// restore() afterwards.
(:test)
module FreshWatch {
    function clear() {
        var kept = [ Application.Storage.getValue(Store.SERVER),
            Application.Storage.getValue(Store.TOKEN),
            Application.Storage.getValue(Store.TYPED_SERVER) ];
        AbsApi.logout();
        Application.Properties.setValue(Settings.SERVER_URL, "");
        Application.Properties.setValue(Settings.API_KEY, "");
        return kept;
    }
    function restore(kept) {
        AbsApi.logout();
        Application.Properties.setValue(Settings.SERVER_URL, "");
        if (kept[0] != null) { Application.Storage.setValue(Store.SERVER, kept[0]); }
        if (kept[1] != null) { Application.Storage.setValue(Store.TOKEN, kept[1]); }
        if (kept[2] != null) { Application.Storage.setValue(Store.TYPED_SERVER, kept[2]); }
    }
    function codeReply() {
        return { "deviceCode" => "d", "code" => "WXYZ-2345", "interval" => 5,
            "url" => "https://books.example.com/device" };
    }
}

(:test)
function cableInstallSignsInWithAnAddressAndACode(logger) {
    var kept = FreshWatch.clear();
    var view = new CodeLoginView();
    Test.assertEqual(view.state(), CodeState.ASK);

    view.setField(0, "https://books.example.com/api/watch/");
    Test.assertEqual(view.state(), CodeState.GET);
    Test.assertMessage(Setup.isUnconfigured(), "an unproven address is not saved as the server");

    view.onStart(200, FreshWatch.codeReply());
    Test.assertEqual(view.state(), CodeState.CODE);
    Test.assertEqual(view.code(), "WXYZ-2345");
    Test.assertEqual(view.url(), "books.example.com/device");

    // Hidden, so the test's view never replaces a real one.
    view.onHide();
    view.onToken(200, { "status" => "approved", "user" => { "token" => "t" } });
    Test.assertEqual(view.state(), CodeState.DONE);
    Test.assertEqual(AbsApi.serverUrl(), "https://books.example.com/api/watch");
    Test.assertEqual(AbsApi.authToken(), "t");
    Test.assertMessage(Application.Storage.getValue(Store.TYPED_SERVER) == null,
        "the typed address is dropped once the login is saved");

    FreshWatch.restore(kept);
    logger.debug("address, then code, then signed in: no username or password");
    return true;
}

// The address costs around 190 button presses, so closing the app before the
// code is approved must not lose it. It must not count as configured either:
// that would hide the set-up menu and override the address set on the phone.
(:test)
function typedAddressSurvivesARestart(logger) {
    var kept = FreshWatch.clear();
    new CodeLoginView().setField(0, "https://books.example.com/api/watch");

    var again = new CodeLoginView();
    Test.assertEqual(again.state(), CodeState.ASK);
    Test.assertEqual(again.server(), "https://books.example.com/api/watch");
    Test.assertEqual(new LoginView().creds().server, "https://books.example.com/api/watch");
    Test.assertMessage(Setup.isUnconfigured(), "still the first run");

    Application.Properties.setValue(Settings.SERVER_URL, "https://phone.example.com/api/watch");
    Test.assertEqual(AbsApi.serverUrl(), "https://phone.example.com/api/watch");
    Test.assertEqual(new CodeLoginView().server(), "https://phone.example.com/api/watch");

    FreshWatch.restore(kept);
    logger.debug("a typed address only pre-fills the keyboard");
    return true;
}

// The store install with the address set in Garmin Connect: straight to the
// code, nothing typed.
(:test)
function addressFromThePhoneGoesStraightToTheCode(logger) {
    var kept = FreshWatch.clear();
    Application.Properties.setValue(Settings.SERVER_URL, "https://phone.example.com/api/watch");
    var view = new CodeLoginView();
    Test.assertEqual(view.state(), CodeState.GET);
    Test.assertEqual(view.server(), "https://phone.example.com/api/watch");
    FreshWatch.restore(kept);
    logger.debug("no keyboard when the phone gave the address");
    return true;
}

// Every failure must leave a way on that keeps what was typed.
(:test)
function failedCodeSignInKeepsTheAddress(logger) {
    var kept = FreshWatch.clear();
    var url = "https://boks.example.com/api/watch";
    var view = new CodeLoginView();

    // Cancelled before any address: back to the set-up menu.
    view.cancelFlow();
    Test.assertEqual(view.state(), CodeState.CANCELLED);

    // Unreachable: the options open, and correcting starts from what was typed.
    view.setField(0, url);
    view.onStart(-300, null);
    Test.assertMessage(view.failed(), "a server that can't be reached is a failure");
    view.editServer();
    Test.assertEqual(view.state(), CodeState.ASK);
    Test.assertEqual(view.server(), url);

    // Cancelling the correction returns to the error, not out of the flow.
    view.cancelFlow();
    Test.assertMessage(view.failed(), "back to the error");

    // Something answers, but it isn't the watch API (say /api/watch is missing).
    view.onHealth(-400, null);
    Test.assertMessage(view.failed() && !view.noCodes(), "a wrong address may still have codes");

    // A real watch API without code sign-in: the password path is open, and it
    // starts at the username because the address is already in hand.
    view.onHealth(200, "ok");
    Test.assertMessage(view.failed() && view.noCodes(), "this server has no code sign-in");
    var typed = new LoginView();
    typed.useServer(view.server());
    Test.assertEqual(typed.state(), 1);
    Test.assertEqual(typed.creds().server, url);

    FreshWatch.restore(kept);
    logger.debug("no failure makes the reader type the address again");
    return true;
}

(:test)
function serverNameIsEnough(logger) {
    var kept = FreshWatch.clear();
    var path = AbsApi.apiPath();
    Test.assertEqual(AbsApi.typedServer("books.example.com"), "https://books.example.com" + path);
    Test.assertEqual(AbsApi.typedServer("books.example.com/"), "https://books.example.com" + path);
    Test.assertEqual(AbsApi.typedServer("http://10.0.2.2:8001"), "http://10.0.2.2:8001" + path);
    // A path that was typed stays as it is.
    Test.assertEqual(AbsApi.typedServer("https://example.com/books/api/watch"),
        "https://example.com/books/api/watch");
    // Nothing typed is not an address.
    Test.assertMessage(AbsApi.typedServer("") == null, "empty");
    Test.assertMessage(AbsApi.typedServer("https://") == null, "only a scheme");

    // The keyboard opens with the short form, and it must lead back to the same
    // address.
    var short = AbsApi.shortServer("https://books.example.com" + path);
    Test.assertEqual(short, "books.example.com");
    Test.assertEqual(AbsApi.typedServer(short), "https://books.example.com" + path);
    Test.assertEqual(AbsApi.shortServer("http://10.0.2.2:8001" + path), "http://10.0.2.2:8001");
    Test.assertEqual(AbsApi.shortServer(AbsApi.defaultServer()), "");
    FreshWatch.restore(kept);
    logger.debug("a server's name is enough, and the keyboard shows no more than that");
    return true;
}

// The system keyboard silently stops at 32 characters and cuts a starting text
// to 31, so a text of that size must be finished on the wheel, never used as is.
(:test)
function fullKeyboardNeverPassesForAWholeAddress(logger) {
    var kept = FreshWatch.clear();
    var cut = "http://storyteller.local:8001/ap";
    Test.assertEqual(cut.length(), TextEntry.KEYBOARD_MAX);

    var view = new CodeLoginView();
    new FieldDelegate(view, 0).onTextEntered(cut, true);
    Test.assertEqual(view.state(), CodeState.ASK);
    // The wheel hands over the whole text, whatever its length.
    view.setField(0, cut + "i/watch");
    Test.assertEqual(view.state(), CodeState.GET);
    Test.assertEqual(view.server(), "http://storyteller.local:8001/api/watch");

    // The same for the typed sign-in, where a long password was cut too.
    var login = new LoginView();
    new FieldDelegate(login, 0).onTextEntered("books.example.com", true);
    new FieldDelegate(login, 1).onTextEntered("tester", true);
    new FieldDelegate(login, 2).onTextEntered("0123456789012345678901234567890-", true);
    Test.assertEqual(login.state(), 2);
    login.setField(2, "0123456789012345678901234567890-longer");
    Test.assertEqual(login.state(), 3);
    Test.assertEqual(login.creds().password, "0123456789012345678901234567890-longer");

    // Shorter, or longer than the old limit allows: complete.
    Test.assertMessage(!TextEntry.mayBeCut("books.example.com"), "short text is whole");
    Test.assertMessage(!TextEntry.mayBeCut(cut + "i"), "a newer keyboard goes past 32");
    FreshWatch.restore(kept);
    logger.debug("a full keyboard leads to the wheel, not to a broken address");
    return true;
}
