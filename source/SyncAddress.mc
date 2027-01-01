using Toybox.Application;
using Toybox.Graphics;
using Toybox.Timer;
using Toybox.WatchUi;

// On-watch setup for the optional download address (see AbsApi.sidecarBase).
// One field, same shape as ProxyHeaderView: name it, open the keyboard from a
// timer, and act on the result once the keyboard has closed.
module SyncAddress {
    // An address that the phone found says so, because it can change with each
    // sync. Until then, a typed .local name shows as it was typed.
    function summary() {
        if (AbsApi.findsByPhone()) {
            if (Application.Storage.getValue(Store.PHONE_SERVER) != null) {
                return WatchUi.loadResource(Rez.Strings.syncAddressPhone) + " " + AbsApi.shortSyncServer();
            }
            var typed = AbsApi.typedSyncServer();
            if (typed.length() > 0) { return typed; }
        }
        return (AbsApi.syncServer() == null)
            ? WatchUi.loadResource(Rez.Strings.syncAddressNone) : AbsApi.shortSyncServer();
    }

    // `item` is the menu row that opened this, so its subtitle can follow.
    function start(item) {
        WatchUi.pushView(new SyncAddressView(item), new LibraryViewDelegate(),
            WatchUi.SLIDE_LEFT);
    }
}

class SyncAddressView extends WatchUi.View {
    private var mState;   // 0 typing, 1 save and leave, 2 leave
    private var mText;
    private var mPart;    // text that filled the keyboard, to finish on the wheel
    private var mTimer;
    private var mItem;

    function initialize(item) {
        View.initialize();
        mItem = item;
        mState = 0;
        mText = AbsApi.typedSyncServer();
        mPart = null;
        mTimer = null;
    }

    // Runs on first show and each time a keyboard closes.
    function onShow() {
        mTimer = new Timer.Timer();
        if (mState == 0) {
            mTimer.start(method(:openField), 900, false);
            return;
        }
        if (mState == 1) {
            AbsApi.saveSyncServer(mText);
            if (mItem != null) { mItem.setSubLabel(SyncAddress.summary()); }
        }
        // Leave from a timer: popView from inside onShow can lock the UI thread.
        mTimer.start(method(:close), 100, false);
    }

    function onHide() {
        if (mTimer != null) { mTimer.stop(); mTimer = null; }
    }

    function openField() {
        mTimer = null;
        if (mPart != null) {
            TextEntry.openMore(self, 0, mPart, false);
            return;
        }
        TextEntry.open(self, 0, mText,
            WatchUi.loadResource(Rez.Strings.syncAddress), false);
    }

    function close() {
        mTimer = null;
        var saved = (mState == 1);
        // Pop first: flash may push a view of its own (see ProxyHeaderView).
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
        if (saved) { Notify.flash(Rez.Strings.syncAddressSaved); }
    }

    // TextEntry callbacks - same contract LoginView implements.
    function fieldFull(field, text) { mPart = text; }
    function setField(field, text) {
        mPart = null;
        mText = text;
        mState = 1;
    }
    function cancelFlow() { mState = 2; }

    function onUpdate(dc) {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.drawText(dc.getWidth() / 2, dc.getHeight() / 2, Graphics.FONT_SMALL,
            WatchUi.loadResource(Rez.Strings.syncAddressField),
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }
}
