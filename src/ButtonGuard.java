package local.captionwatch.volume;

/** All calls are serialized on the service main looper. No persistent state. */
final class ButtonGuard {
    interface Button {
        boolean isShown();
        boolean hide();
    }

    private static final long FIRST_GAP = 500;
    private static final long MAX_GAP = 30_000;
    private static final long RESET_AFTER = 60_000;
    private final Button button;
    private long lastWrite = -RESET_AFTER;
    private long gap = FIRST_GAP;
    long changes;
    long fixes;
    long errors;
    String state = "STARTING";

    ButtonGuard(Button button) {
        this.button = button;
    }

    // A positive return value requests ONE postponed check for an observed
    // re-enable during a burst. A normal correction never schedules a timer.
    long reconcile(long now) {
        boolean reading = true;
        try {
            if (!button.isShown()) {
                state = "READY";
                return 0;
            }
            long elapsed = now - lastWrite;
            if (elapsed < gap) {
                state = "COOLDOWN";
                return gap - elapsed;
            }
            gap = elapsed >= RESET_AFTER ? FIRST_GAP : Math.min(MAX_GAP, gap * 2);
            lastWrite = now;
            reading = false;
            if (!button.hide()) {
                fail("WRITE_ERROR");
            } else {
                reading = true;
                if (button.isShown()) {
                    fail("VERIFY_ERROR");
                } else {
                    fixes++;
                    state = "READY";
                }
            }
        } catch (SecurityException e) {
            fail(reading ? "READ_ERROR" : "NO_PERMISSION");
        } catch (RuntimeException e) {
            fail(reading ? "READ_ERROR" : "WRITE_ERROR");
        }
        return 0;
    }

    private void fail(String error) {
        errors++;
        state = error;
    }
}
