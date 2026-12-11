Crispy Setup Loader 0.2.11-csp031-test

The supplied screenshot confirms that v0.2.10's observer runs on CSP 0.3.1 / 4302.
Loading was cancelled by the broad user-interaction check, before ac.loadSetup
was called. This build removes generic mouse-click/keyboard-capture cancellation.
The opening click or unrelated keyboard focus no longer cancels the countdown.

Cancel auto-load this join explicitly cancels pending or future auto-loading.
Leaving the setup screen or a manual app load still cancels a pending request.
There is one automatic attempt after 1 second (optional 0.5); no retries.
The setup observer and its activation remain as in 0.2.10.

INSTALL: Fully close AC. Back up the old app outside apps/lua and extract the
ZIP into the AC installation, replacing its app files. No duplicate app copies.
Restore the backup with the game closed to roll back.

TEST: Remember the intended setup, enable auto-load, then restart the session.
Open the game setup screen and wait for Auto-loaded or CSP rejected load/error.
Do not manually choose or edit a setup in the GAME during the short countdown:
this build does not observe game load/save events, so the pending automatic
load can replace such a choice. Wait for it to finish or explicitly cancel it.
Check setup values, normal Load list, save folder (not ?), and save/reload a
uniquely named setup. Reopening must not trigger another automatic load.

No menu/setup-file/list listeners, list refresh, setup saving/name-changing API
calls or setup-file writes. Game saves are not automatically remembered: use
Refresh list and Remember selected. Preferences/target/delay apply NEXT join.
No in-game validation of this revision has been performed here; native CSP
load/list/save behavior still requires the test above. If it fails, send status.
