using Toybox.Application;
using Toybox.Communications;
using Toybox.Test;

// The optional download address: used for everything a sync sends, and for
// nothing else.
(:test)
module SyncAddressFixtures {
    const MAIN = "https://books.example.com/api";
    const HOME = "http://192.168.1.20:8001";
    function clear() {
        AbsApi.logout();
        AbsApi.syncing = false;
        PodcastFixtures.clear();
    }
    // What saveSyncServer makes of `text`, with the sign-in address `main`.
    function saved(main, text) {
        AbsApi.logout();
        if (main != null) { AbsApi.saveLogin(main, "t"); }
        AbsApi.saveSyncServer(text);
        return AbsApi.syncServer();
    }
}

(:test)
function syncAddressFillsInWhatIsLeftOut(logger) {
    var main = "https://books.example.com" + AbsApi.apiPath();
    var path = AbsApi.apiPath();
    // An IP address can't have a trusted certificate, a name can.
    Test.assertEqual(SyncAddressFixtures.saved(main, "192.168.1.20:8001"), "http://192.168.1.20:8001" + path);
    Test.assertEqual(SyncAddressFixtures.saved(main, "192.168.1.20"), "http://192.168.1.20" + path);
    Test.assertEqual(SyncAddressFixtures.saved(main, "home.example.com"), "https://home.example.com" + path);
    Test.assertEqual(SyncAddressFixtures.saved(main, "3com.example.com"), "https://3com.example.com" + path);
    // A typed scheme or path stays.
    Test.assertEqual(SyncAddressFixtures.saved(main, "https://192.168.1.20"), "https://192.168.1.20" + path);
    Test.assertEqual(SyncAddressFixtures.saved(main, "http://nas:8001/x/"), "http://nas:8001/x");
    Test.assertEqual(SyncAddressFixtures.saved(null, "192.168.1.20:8001"), "http://192.168.1.20:8001" + path);
    // Nothing typed turns it off.
    AbsApi.saveSyncServer("192.168.1.20");
    AbsApi.saveSyncServer("");
    Test.assertMessage(AbsApi.syncServer() == null, "cleared");
    SyncAddressFixtures.clear();
    return true;
}

(:test)
function syncAddressShowsWhatWasTyped(logger) {
    var main = "https://books.example.com" + AbsApi.apiPath();
    var typed = ["192.168.1.20:8001", "home.example.com", "http://nas:8001"];
    for (var i = 0; i < typed.size(); ++i) {
        SyncAddressFixtures.saved(main, typed[i]);
        Test.assertEqual(AbsApi.shortSyncServer(), typed[i]);
        Test.assertEqual(SyncAddress.summary(), typed[i]);
    }
    AbsApi.saveSyncServer("");
    Test.assertEqual(AbsApi.shortSyncServer(), "");
    SyncAddressFixtures.clear();
    return true;
}

(:test)
function syncAddressIsUsedForTheSyncOnly(logger) {
    SyncResumeFixtures.queueManual();
    AbsApi.saveLogin(SyncAddressFixtures.MAIN, "t");
    Application.Storage.setValue(Store.SYNC_SERVER, SyncAddressFixtures.HOME);
    Test.assertEqual(AbsApi.sidecarBase(), SyncAddressFixtures.MAIN);
    var delegate = new PodcastDelegateHarness();
    delegate.onStartSync();
    Test.assertEqual(delegate.lastUrl.find(SyncAddressFixtures.HOME + "/transcode?"), 0);
    Test.assertEqual(AbsApi.sidecarBase(), SyncAddressFixtures.HOME);
    delegate.callback.invoke(200, new PodcastFakeAudio());
    // Not reachable: the saved message names the part, the address and the code.
    for (var i = 0; i < 3; ++i) { delegate.callback.invoke(0, null); }
    var detail = Application.Storage.getValue(Store.LAST_SYNC_ERROR);
    Test.assertMessage(detail.find("Part 2/3 from\nhttp://192.168.1.20:8001\n") != null, detail);
    Test.assertMessage(detail.find("(0)") != null, detail);
    // The position exchange that ends the run still uses it.
    Test.assertEqual(AbsApi.sidecarBase(), SyncAddressFixtures.HOME);
    // One answer per book on the watch.
    for (var i = 0; (i < 50) && (delegate.completed == 0); ++i) {
        delegate.progressWorker.respond(200, {});
    }
    Test.assertEqual(delegate.completed, 1);
    Test.assertEqual(AbsApi.sidecarBase(), SyncAddressFixtures.MAIN);
    SyncAddressFixtures.clear();
    return true;
}

(:test)
function syncAddressEndsWithAStoppedSync(logger) {
    SyncResumeFixtures.queueManual();
    AbsApi.saveLogin(SyncAddressFixtures.MAIN, "t");
    Application.Storage.setValue(Store.SYNC_SERVER, SyncAddressFixtures.HOME);
    var delegate = new PodcastDelegateHarness();
    delegate.onStartSync();
    delegate.onStopSync();
    Test.assertEqual(AbsApi.sidecarBase(), SyncAddressFixtures.MAIN);
    SyncAddressFixtures.clear();
    return true;
}

(:test)
function syncWithoutADownloadAddressIsUnchanged(logger) {
    SyncResumeFixtures.queueManual();
    AbsApi.saveLogin(SyncAddressFixtures.MAIN, "t");
    var delegate = new PodcastDelegateHarness();
    delegate.onStartSync();
    Test.assertEqual(delegate.lastUrl.find(SyncAddressFixtures.MAIN + "/transcode?"), 0);
    delegate.onStopSync();
    SyncAddressFixtures.clear();
    return true;
}

// The sign-in token goes to the download address, so it must not stay behind
// when the account moves to another server.
(:test)
function syncAddressFollowsTheAccount(logger) {
    SyncAddressFixtures.saved(SyncAddressFixtures.MAIN, "192.168.1.20");
    AbsApi.saveLogin(SyncAddressFixtures.MAIN + "/", "t2");
    Test.assertMessage(AbsApi.syncServer() != null, "same server keeps it");
    AbsApi.clearToken();
    Test.assertMessage(AbsApi.syncServer() != null, "an expired session keeps it");
    AbsApi.saveLogin("https://other.example.com", "t3");
    Test.assertMessage(AbsApi.syncServer() == null, "another server drops it");
    AbsApi.saveSyncServer("192.168.1.20");
    AbsApi.logout();
    Test.assertMessage(AbsApi.syncServer() == null, "log out drops it");
    SyncAddressFixtures.clear();
    return true;
}

(:test)
class SyncAddressFixturesItem {
    var label;
    function setSubLabel(text) { label = text; }
}

// A keyboard answer saves and updates the row; Back changes nothing.
(:test)
function syncAddressViewSavesOnlyAnAnswer(logger) {
    SyncAddressFixtures.clear();
    var item = new SyncAddressFixturesItem();
    var view = new SyncAddressView(item);
    view.setField(0, "192.168.1.20:8001");
    view.onShow(); view.onHide();
    Test.assertEqual(AbsApi.shortSyncServer(), "192.168.1.20:8001");
    Test.assertEqual(item.label, "192.168.1.20:8001");
    view = new SyncAddressView(item);
    view.cancelFlow();
    view.onShow(); view.onHide();
    Test.assertEqual(AbsApi.shortSyncServer(), "192.168.1.20:8001");
    SyncAddressFixtures.clear();
    return true;
}

// What a Storyteller+ server sends at sign-in replaces typing.
(:test)
function syncAddressComesFromTheServer(logger) {
    var relay = "http://127.0.0.1:8001/api/watch";
    var sent = { "token" => "stw_x", "url" => "http://192.168.1.20:8001/api/watch" };
    SyncAddressFixtures.clear();
    AbsApi.saveLogin(relay, "t");
    AbsApi.saveDownload(sent);
    Test.assertEqual(AbsApi.sidecarBase(), relay);
    Test.assertEqual(AbsApi.requestToken(), "t");
    AbsApi.syncing = true;
    Test.assertEqual(AbsApi.sidecarBase(), sent["url"]);
    Test.assertEqual(AbsApi.requestToken(), "stw_x");
    // A typed address wins, and gets the same limited token.
    AbsApi.saveSyncServer("10.0.0.5:8001");
    Test.assertEqual(AbsApi.sidecarBase(), "http://10.0.0.5:8001" + AbsApi.apiPath());
    Test.assertEqual(AbsApi.requestToken(), "stw_x");
    // An address the watch reaches by itself is kept, with its own token.
    AbsApi.saveLogin("https://books.example.com/api/watch", "t2");
    AbsApi.saveDownload(sent);
    Test.assertEqual(AbsApi.sidecarBase(), "https://books.example.com/api/watch");
    Test.assertEqual(AbsApi.requestToken(), "t2");
    SyncAddressFixtures.clear();
    return true;
}

// A server without it, or an odd reply, leaves everything as it was; the next
// sign-in never keeps the last one's.
(:test)
function syncAddressIgnoresWhatIsNotSent(logger) {
    var relay = "http://127.0.0.1:8001/api/watch";
    var odd = [null, "x", {}, { "token" => 5, "url" => 7 }, { "url" => "ftp://a" }];
    for (var i = 0; i < odd.size(); ++i) {
        SyncAddressFixtures.clear();
        AbsApi.saveLogin(relay, "t");
        AbsApi.saveDownload({ "token" => "stw_x", "url" => "http://192.168.1.20" });
        AbsApi.saveLogin(relay, "t2");
        AbsApi.saveDownload(odd[i]);
        AbsApi.syncing = true;
        Test.assertEqual(AbsApi.sidecarBase(), relay);
        Test.assertEqual(AbsApi.requestToken(), "t2");
    }
    SyncAddressFixtures.clear();
    return true;
}

// A failed book waits an hour before it asks for a sync. A new address ends
// the wait, so the correction doesn't look as if it changed nothing.
(:test)
function syncAddressEndsTheWaitAfterAFailure(logger) {
    SyncResumeFixtures.queueManual();
    AbsApi.saveLogin(SyncAddressFixtures.MAIN, "t");
    AbsApi.saveSyncServer("http://storyteller.local:8001");
    var delegate = new PodcastDelegateHarness();
    delegate.onStartSync();
    delegate.callback.invoke(200, new PodcastFakeAudio());
    SyncResumeFixtures.failChunk(delegate, -300);
    delegate.progressWorker.respond(200, {});
    Test.assertMessage(!delegate.isSyncNeeded(), "waits after the failure");
    AbsApi.saveSyncServer("192.168.1.20:8001");
    Test.assertMessage(delegate.isSyncNeeded(), "the new address starts it");
    var job = SyncResumeFixtures.job();
    Test.assertMessage(job["retryAt"] == null, "no wait left");
    Test.assertEqual(job["done"], 1);
    // So does one that the server sends at sign-in.
    job["retryAt"] = Progress.nowSec() + PodcastSchedule.RETRY;
    JobStore.put(PodcastFixtures.MANUAL, job);
    AbsApi.saveDownload({ "url" => "http://192.168.1.30:8001/api/watch" });
    Test.assertMessage(delegate.isSyncNeeded(), "the server's address starts it");
    SyncAddressFixtures.clear();
    return true;
}

// The phone's answer is used for a sync, below a typed address and above the
// one from the sign-in. It is only asked when there is a limited token.
(:test)
function syncAddressAsksThePhone(logger) {
    var relay = "http://127.0.0.1:8001" + AbsApi.apiPath();
    var home = "http://192.168.1.20:8001" + AbsApi.apiPath();
    SyncAddressFixtures.clear();
    AbsApi.saveLogin(relay, "t");
    Test.assertMessage(!AbsApi.asksPhone(), "never without the limited token");
    AbsApi.saveDownload({ "token" => "stw_x", "url" => home });
    Test.assertMessage(AbsApi.asksPhone(), "asks");
    Test.assertEqual(AbsApi.phoneQuestion()["port"], "8001");
    Test.assertEqual(AbsApi.phoneQuestion()["home"], home);
    AbsApi.savePhoneServer("http://192.168.43.1:8001");
    Test.assertEqual(AbsApi.syncServer(), "http://192.168.43.1:8001" + AbsApi.apiPath());
    // No usable answer keeps it.
    var odd = [null, 5, "", "ftp://a", {}];
    for (var i = 0; i < odd.size(); ++i) { AbsApi.savePhoneServer(odd[i]); }
    Test.assertEqual(AbsApi.syncServer(), "http://192.168.43.1:8001" + AbsApi.apiPath());
    AbsApi.saveSyncServer("10.0.0.5:8001");
    Test.assertMessage(!AbsApi.asksPhone(), "a typed address wins");
    Test.assertEqual(AbsApi.syncServer(), "http://10.0.0.5:8001" + AbsApi.apiPath());
    AbsApi.saveSyncServer("");
    // A new sign-in starts over, and an address of its own never asks.
    AbsApi.saveLogin("https://books.example.com/api/watch", "t2");
    AbsApi.saveDownload({ "token" => "stw_y" });
    Test.assertMessage(!AbsApi.asksPhone(), "reachable without the phone");
    Test.assertMessage(AbsApi.syncServer() == null, "forgotten");
    SyncAddressFixtures.clear();
    return true;
}

// A typed .local name means "ask the phone" when the phone is the way in. Its
// name is kept, and the watch never tries it by itself.
(:test)
function syncAddressLeavesLocalNamesToThePhone(logger) {
    var relay = "http://127.0.0.1:8001" + AbsApi.apiPath();
    var names = ["storyteller.local:8001", "http://Nas.LOCAL", "https://storyteller.local/x"];
    for (var i = 0; i < names.size(); ++i) {
        SyncAddressFixtures.clear();
        AbsApi.saveLogin(relay, "t");
        AbsApi.saveSyncServer(names[i]);
        Test.assertMessage(AbsApi.syncServer() == null, "nowhere yet");
        Test.assertMessage(!AbsApi.asksPhone() && AbsApi.needsSignIn(), "no token");
        Test.assertMessage(AbsApi.syncProblem() != null, "says so");
        AbsApi.saveDownload({ "token" => "stw_x" });
        Test.assertMessage(AbsApi.asksPhone() && !AbsApi.needsSignIn(), "asks");
        Test.assertEqual(SyncAddress.summary(), AbsApi.typedSyncServer());
        AbsApi.savePhoneServer("http://192.168.1.20:8001");
        Test.assertEqual(AbsApi.syncServer(), "http://192.168.1.20:8001" + AbsApi.apiPath());
        Test.assertMessage(SyncAddress.summary().find("192.168.1.20:8001") != null, "shows what was found");
        Test.assertMessage(AbsApi.syncProblem() == null, "has an address");
        Test.assertMessage(AbsApi.typedSyncServer().length() > 0, "the name is kept");
    }
    // Not a .local name, or an account that is reached without the phone.
    var fixed = ["local", "a.localhost", "x.local.example.com", "10.0.0.5:8001"];
    for (var i = 0; i < fixed.size(); ++i) {
        AbsApi.saveSyncServer(fixed[i]);
        Test.assertMessage(!AbsApi.asksPhone() && (AbsApi.syncServer() != null), fixed[i]);
        Test.assertEqual(SyncAddress.summary(), fixed[i]);
    }
    AbsApi.saveLogin(SyncAddressFixtures.MAIN, "t");
    AbsApi.saveSyncServer("nas.local");
    Test.assertMessage(AbsApi.syncServer().find("nas.local") != null, "as before");
    Test.assertMessage(AbsApi.syncProblem() == null, "not through the phone");
    SyncAddressFixtures.clear();
    return true;
}
