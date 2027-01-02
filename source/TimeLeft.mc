using Toybox.Lang;
using Toybox.WatchUi;

// How much listening is left in a downloaded book, for its row in PlayMenu.
// It needs no request: the file durations came with the download, and the
// position is the one that playback and each sync keep in Progress.
module TimeLeft {

    // Seconds left at `speed`, or null when the book's length isn't known.
    // `entry` is the book's Progress entry, null when nobody started it.
    // Positions count at normal speed, so a faster download takes less time
    // than what is left of the book.
    function seconds(durs, entry, speed) {
        if (!(durs instanceof Lang.Array)) { return null; }
        var total = 0;
        for (var i = 0; i < durs.size(); ++i) {
            if (durs[i] != null) { total += durs[i]; }
        }
        if (total <= 0) { return null; }
        if (Progress.entryFinished(entry)) { return 0; }
        var at = ((entry != null) && (entry[0] != null)) ? entry[0] : 0;
        if (at < 0) { at = 0; }
        // A book can end a little later than its durations say, because each
        // one is cut to whole seconds.
        if (at > total) { at = total; }
        // In two steps: left * 100 could overflow.
        var left = (total - at).toNumber();
        var pct = PlaybackSpeed.normalize(speed);
        return (left / pct).toNumber() * 100 + ((left % pct) * 100 / pct).toNumber();
    }

    // "3h 12m left", "Finished", or null when the length isn't known. Short,
    // because a row that is still downloading also shows its percentage.
    function label(durs, entry, speed) {
        var left = seconds(durs, entry, speed);
        if (left == null) { return null; }
        if (Progress.entryFinished(entry)) { return WatchUi.loadResource(Rez.Strings.bookFinished); }
        var minutes = (left / 60).toNumber();
        if (minutes < 1) { return WatchUi.loadResource(Rez.Strings.leftUnderMinute); }
        var hours = (minutes / 60).toNumber();
        if (hours < 1) {
            return Lang.format(WatchUi.loadResource(Rez.Strings.leftMinutes), [minutes]);
        }
        return Lang.format(WatchUi.loadResource(Rez.Strings.leftHours), [hours, minutes - hours * 60]);
    }
}
