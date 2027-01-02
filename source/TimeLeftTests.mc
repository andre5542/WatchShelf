using Toybox.Application;
using Toybox.Test;

// The listening time left under each downloaded book (TimeLeft, PlayMenu).
(:test)
module TimeLeftFixtures {
    // A book of two files, 3 h 20 min, fully downloaded unless `parts` says less.
    const DURS = [7200, 4800];
    function book(parts, speed) {
        DeleteFixtures.clear();
        BookStore.ensureMeta(DeleteFixtures.BOOK, "Book", "Author", DURS, 0, speed);
        DeleteFixtures.writePages(DeleteFixtures.BOOK, BookStore.SLOT_PRIMARY,
            (parts == null) ? Chunks.total(DURS) : parts);
        BookStore.addToIndex(DeleteFixtures.BOOK);
    }
    function row(menu) {
        return menu.getItem(menu.findItemById(DeleteFixtures.BOOK)).getSubLabel();
    }
}

(:test)
function timeLeftWordsFollowTheLength(logger) {
    Test.assertEqual(TimeLeft.label([7200, 4800], null, 100), "3h 20m left");
    Test.assertEqual(TimeLeft.label([7200, 4800], [480, 1, false], 100), "3h 12m left");
    Test.assertEqual(TimeLeft.label([7200], [3600, 1, false], 100), "1h 0m left");
    Test.assertEqual(TimeLeft.label([7200], [3601, 1, false], 100), "59m left");
    Test.assertEqual(TimeLeft.label([7200], [7140.5, 1, false], 100), "Under 1m left");
    Test.assertEqual(TimeLeft.label([360000], null, 100), "100h 0m left");
    return true;
}

// Positions count at normal speed; the listener hears the faster audio.
(:test)
function timeLeftCountsTheDownloadedSpeed(logger) {
    Test.assertEqual(TimeLeft.label([7200, 4800], [1200, 1, false], 150), "2h 0m left");
    Test.assertEqual(TimeLeft.label([7200, 4800], null, 200), "1h 40m left");
    return true;
}

(:test)
function timeLeftOddValues(logger) {
    // No usable length: no time, and no crash.
    Test.assert(TimeLeft.label(null, [60, 1, false], 100) == null);
    Test.assert(TimeLeft.label([], null, 100) == null);
    Test.assert(TimeLeft.label([0, null], null, 100) == null);
    // A place past the end, or before the start.
    Test.assertEqual(TimeLeft.label([600], [605, 1, false], 100), "Under 1m left");
    Test.assertEqual(TimeLeft.label([600], [-5, 1, false], 100), "10m left");
    Test.assertEqual(TimeLeft.label([600], [null, 1, false], 100), "10m left");
    // The longest length a download accepts must not overflow.
    Test.assertEqual(TimeLeft.label([999999936], null, 200), "138888h 52m left");
    return true;
}

(:test)
function timeLeftFinishedBook(logger) {
    Test.assertEqual(TimeLeft.label([7200], [7200, 1, false, true], 100), "Finished");
    // Started again: playback records a position that isn't finished.
    Test.assertEqual(TimeLeft.label([7200], [60, 2, true, false], 100), "1h 59m left");
    return true;
}

// Downloaded: only the time. Still downloading: the percentage too.
(:test)
function playMenuShowsTheTimeLeft(logger) {
    TimeLeftFixtures.book(null, 100);
    Test.assertEqual(TimeLeftFixtures.row(new PlayMenu()), "3h 20m left");
    Progress.record(DeleteFixtures.BOOK, 480, 100, false);
    Test.assertEqual(TimeLeftFixtures.row(new PlayMenu()), "3h 12m left");
    var all = Chunks.total(TimeLeftFixtures.DURS);
    TimeLeftFixtures.book(1, 100);
    Test.assertEqual(TimeLeftFixtures.row(new PlayMenu()),
        "3h 20m left, " + (100 / all).toNumber() + "% synced");
    DeleteFixtures.clear();
    return true;
}

// Listened further on the phone: the next sync brings the place, and the open
// list must show it. An older place from the server changes nothing.
(:test)
function playMenuFollowsAPlaceFromAnotherDevice(logger) {
    TimeLeftFixtures.book(null, 100);
    Progress.record(DeleteFixtures.BOOK, 480, 100, false);
    var menu = new PlayMenu();
    Progress.mergeServer(DeleteFixtures.BOOK, 4800, 200, false);
    menu.onShow();
    Test.assertEqual(TimeLeftFixtures.row(menu), "2h 0m left");
    Progress.mergeServer(DeleteFixtures.BOOK, 60, 150, false);
    menu.onShow();
    Test.assertEqual(TimeLeftFixtures.row(menu), "2h 0m left");
    Progress.mergeServer(DeleteFixtures.BOOK, 12000, 300, true);
    menu.onShow();
    Test.assertEqual(TimeLeftFixtures.row(menu), "Finished");
    DeleteFixtures.clear();
    return true;
}

// The parked speed is on the watch too; only the active one is played.
(:test)
function playMenuTimeFollowsTheActiveSpeed(logger) {
    TimeLeftFixtures.book(null, 100);
    DeleteFixtures.writePages(DeleteFixtures.BOOK, BookStore.SLOT_ALT,
        Chunks.total(TimeLeftFixtures.DURS));
    var meta = BookStore.get(DeleteFixtures.BOOK);
    meta["alt"] = 200;
    Application.Storage.setValue(BookStore.key(DeleteFixtures.BOOK), meta);
    var menu = new PlayMenu();
    Test.assertEqual(TimeLeftFixtures.row(menu), "3h 20m left");
    Test.assert(BookStore.switchTo(DeleteFixtures.BOOK, 200));
    menu.onShow();
    Test.assertEqual(TimeLeftFixtures.row(menu), "1h 40m left");
    DeleteFixtures.clear();
    return true;
}

// A record with no file lengths keeps the old count.
(:test)
function playMenuWithoutALengthCountsParts(logger) {
    DeleteFixtures.clear();
    BookStore.ensureMeta(DeleteFixtures.BOOK, "Book", "Author", null, 0, 100);
    DeleteFixtures.writePages(DeleteFixtures.BOOK, BookStore.SLOT_PRIMARY, 2);
    BookStore.addToIndex(DeleteFixtures.BOOK);
    Test.assertEqual(TimeLeftFixtures.row(new PlayMenu()), "2 parts");
    DeleteFixtures.clear();
    return true;
}
