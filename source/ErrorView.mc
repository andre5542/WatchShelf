using Toybox.Graphics;
using Toybox.WatchUi;

// Centered single-message view used for errors and short confirmations.
class ErrorView extends WatchUi.View {

    private var mMessage;

    function initialize(message) {
        View.initialize();
        mMessage = message;
    }

    function onUpdate(dc) {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        // A server address can be wider than the screen, and nothing wraps here.
        var font = Graphics.FONT_SMALL;
        if (dc.getTextDimensions(mMessage, font)[0] > dc.getWidth() * 94 / 100) {
            font = Graphics.FONT_XTINY;
        }
        dc.drawText(dc.getWidth() / 2, dc.getHeight() / 2, font,
            mMessage, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }
}
