using Toybox.Application;
using Toybox.Timer;
using Toybox.WatchUi;

// "Play downloaded" -> a list of the downloaded books (one row per BOOK_INDEX
// entry). Selecting a book opens its action menu (Resume / Play from start /
// Delete). This is the play entry point; the old top-level menu no longer plays
// or lists books directly.
//
// PLAIN MenuItem, NO per-row cover art - deliberately. An earlier b34 draft used
// IconMenuItem with BookStore.icon(); that art is dead code today (cover fetch
// was removed in b33, so icon() always returns null and only the placeholder
// glyph rendered), so the IconMenuItem bought nothing while nudging toward the
// per-row-icon pattern the Browse list had to abandon (b29->b30) to stop OOMing
// its unbounded list. Keep this list plain; cover art belongs only on the player
// screen (Media.setAlbumArt), never as menu-row icons.
class PlayMenu extends WatchUi.Menu2 {

    private var mTimer;

    function initialize() {
        Menu2.initialize({ :title => WatchUi.loadResource(Rez.Strings.playDownloaded) });

        var index = Application.Storage.getValue(Store.BOOK_INDEX);
        if (index == null) { index = []; }
        var progress = Progress.all();

        for (var i = 0; i < index.size(); ++i) {
            var itemId = index[i];
            var count = BookStore.count(itemId);
            // Skip a book with no cached chunks - an unplayable transient (the
            // crash window between a delete's un-index and evict). Selecting it
            // would have nothing to play and could start a different book.
            if (count == 0) { continue; }
            var meta = BookStore.get(itemId);
            var title = ((meta != null) && (meta["title"] != null)) ? meta["title"] : "Book";
            var sub = null;
            if ((meta != null) && (meta["durs"] != null)) {
                sub = TimeLeft.label(meta["durs"], progress[itemId], BookStore.activeSpeed(itemId));
                // Percentage of the suffix intentionally selected for this
                // watch, until all of it is there. Already-listened head chunks
                // are omitted, so a fully cached tail is complete rather than
                // (say) 40% of the whole book. Legacy records default first()
                // to 0 and retain ordinary full-book percentage semantics.
                var needed = Chunks.total(meta["durs"]) - BookStore.first(itemId);
                if ((needed > 0) && ((count < needed) || (sub == null))) {
                    var pct = ((count * 100) / needed.toFloat()).toNumber();
                    if (pct < 1) { pct = 1; }
                    if (pct > 100) { pct = 100; }
                    var synced = pct.toString() + "% " + WatchUi.loadResource(Rez.Strings.synced);
                    sub = (sub == null) ? synced : sub + ", " + synced;
                }
            }
            // Corrupt/pre-duration legacy metadata should stay visible rather
            // than crashing the whole menu; retain the old count fallback.
            if (sub == null) {
                sub = count.toString() + " part" + ((count == 1) ? "" : "s");
            }
            addItem(new WatchUi.MenuItem(title, sub, itemId, null));
        }
    }

    // Back here from a book's Delete, or from a sync that moved the
    // percentages or the positions: the list must follow. A list left empty
    // (the last book deleted) goes back to the main menu - from a timer,
    // because popView inside onShow can lock the UI thread on real devices
    // (see ProxyHeader).
    function onShow() {
        MenuRows.sync(self, new PlayMenu());
        if (getItem(0) == null) {
            mTimer = new Timer.Timer();
            mTimer.start(method(:close), 100, false);
        }
    }

    function close() {
        mTimer = null;
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
    }

    function onHide() {
        if (mTimer != null) { mTimer.stop(); mTimer = null; }
    }
}

class PlayMenuDelegate extends WatchUi.Menu2InputDelegate {
    function initialize() {
        Menu2InputDelegate.initialize();
    }

    // A book row -> its per-book action menu. The row id IS the itemId.
    function onSelect(item) {
        var itemId = item.getId();
        var meta = BookStore.get(itemId);
        var title = ((meta != null) && (meta["title"] != null)) ? meta["title"] : "Book";
        WatchUi.pushView(new BookActionMenu(itemId, title),
            new BookActionMenuDelegate(itemId), WatchUi.SLIDE_LEFT);
    }

    function onBack() {
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
    }
}
