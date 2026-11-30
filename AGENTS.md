# AGENTS.md

Operating rules for anyone (human or agent) changing this repository.
Read `SPEC.md` for **what** the app must do and `PROGRESS.md` for **where we are**.
This file is about **how** to change things without breaking the guarantees.

---

## 1. What this project is

A Flutter app that hosts `instagram.com` in a single WebView and exposes **only
Direct Messages**. Feed, Reels feed, Explore, Search, Profile, Settings and any
other Instagram surface are unreachable. Shared reels and posts open as a single
item, never a scrollable feed.

The app's scope also includes **message notifications** (approved 2026-11-29,
specified 2026-11-30). They are delivered by local interception: a listener reads
the notifications Instagram's native app posts and re-posts the useful ones as
the app's own notifications; see `SPEC.md` §12. This means the app now reads
notification previews transiently, in memory only — it still never sees
credentials, never stores messages, and never transmits anything.

The app never sees, stores, or transmits credentials. Login happens inside the
WebView, in Instagram's own pages. That boundary also applies to notifications
unless `SPEC.md` §7 is explicitly amended with a product decision.

Supported platform: **Android** (primary and only tested target). iOS config
exists but is untested. Desktop/web targets are out of scope and must not be
used to validate behavior.

---

## 2. Non-negotiable rules

These are the security and privacy boundaries of the product. Breaking one is a
bug, regardless of how good the reason sounds.

1. **All navigation decisions go through `UrlPolicy`.**
   No `if (url.contains(...))` scattered elsewhere. No exceptions in UI code.
   If a URL needs a new rule, add it to `UrlPolicy` and to the route table in
   `SPEC.md`. This includes notification tap-through: a notification may open the
   inbox or a thread, but the destination must be built by
   `instagram_routes.dart` and judged by `UrlPolicy` like any other navigation.

2. **Deny by default.** A host or route not explicitly allowed is blocked.
   Never write an allow rule that is a wildcard over `instagram.com/*`.

3. **Never allow a non-http(s) scheme.** `intent://`, `instagram://`, `fb://`,
   `market://`, `mailto:`, `tel:`, `whatsapp://` are always cancelled. Launching
   an external app is out of scope and defeats the purpose of the app.

4. **Never handle credentials.** Do not read, log, autofill, or inject into
   password fields. Do not add a native login form. The WebView's own session is
   the only auth mechanism. `CookieManager` is used for exactly two things:
   keeping the session alive and clearing it on user request. If a notification
   mechanism appears to need the WebView session or a password, stop and amend
   this rule and `SPEC.md` §7 first; do not read the session to make
   notifications work.

5. **No network calls of our own.** No telemetry, no analytics, no crash
   reporting, no remote config, no "check for updates". The only HTTP traffic is
   Instagram's. The message-notification feature (`SPEC.md` §12) is local
   interception and makes no network call, so the earlier "notification delivery
   path" exception is not exercised: no service sends or receives anything.

6. **No third-party dependencies without a written justification** in
   `PROGRESS.md`. The dependency surface is deliberately tiny. A package must
   earn its place; "it's convenient" is not a justification. A notification SDK
   or provider is a major addition: its privacy review, backend implications and
   data policy belong in `SPEC.md` §12 and `PROGRESS.md` before the dependency is
   added.

7. **The DOM layer is cosmetic; the URL layer is the guarantee.**
   Anything that depends on an Instagram CSS selector must degrade gracefully
   when the selector stops matching. Never let a cosmetic failure crash the app
   or leave the user on a blocked surface.

   Two surfaces have **no URL at all**: the in-DM reel viewer and the
   client-side sign-up flow (`SPEC.md` §4.7). For those the DOM guard is the only
   defense, and it is best effort exactly like the reel guard. The URL policy
   still governs every address that exists; say so honestly, never claim the DOM
   gives a guarantee.

8. **The reels guard is best effort.** Never describe it as guaranteed. Never
   remove the `block` fallback mode. The in-DM reel viewer has no URL, so it
   cannot be regulated by `UrlPolicy` at all — it is detected and frozen inside
   the page. `SPEC.md` §5.3 and `PROGRESS.md` must both state this honestly.

9. **Notifications are in scope; delivered by local interception.** The product
   decision to add message notifications was made on 2026-11-29 and the mechanism
   was specified on 2026-11-30: a `NotificationListenerService` reads the
   notifications Instagram's native app posts, suppresses engagement noise, and
   re-posts messages as the app's notifications. The privacy boundary, filter
   policy, content modes and acceptance criteria are in `SPEC.md` §12.
   Notifications must not bypass `UrlPolicy`, and the content shown is a user
   setting (default sender + preview). Message previews are read transiently in
   memory and never stored or transmitted.

---

## 3. Architecture at a glance

```
lib/
  main.dart                     bootstrap: settings load + runApp + platform flags
  app.dart                      MaterialApp, theme, route to the browser screen
  core/config/app_config.dart   constants: user agent, start URL, version
  core/settings/app_settings.dart persisted preferences (reels, motion, notifications)
  core/logging/guard_log.dart   in-memory ring buffer of allow/block decisions
  navigation/
    url_policy.dart             PURE DART. classify(Uri) -> UrlDecision
    instagram_routes.dart       route constants and URL builders
  notifications/
    notification_controller.dart Dart side: opt-in, content mode, tap-through target
  webview/
    browser_screen.dart         the WebView host, enforcement wiring, chrome
    webview_settings.dart       the single InAppWebViewSettings factory
  ui/                           settings sheet, debug screen, common widgets
assets/
  css/hide_instagram_chrome.css every selector lives here, nowhere else
  js/guard_document_start.js    history patch, anchor + URL-less control blocking
  js/guard_load.js              sanitizer, chrome hide, reel guard, surface backstop
  test_site/                    fake Instagram pages for automated tests
android/app/src/main/kotlin/... the interception service, classifier, channel
```

Rules that follow from this layout:

- `navigation/*.dart` must stay **pure Dart**: no Flutter imports, no WebView
  imports, no I/O. They are the only files with meaningful unit tests.
- `url_policy.dart` is the **single source of truth** for allowed routes. The
  document-start JS guard gets its rules generated from this file, never
  hand-copied.
- The UI never builds an Instagram URL by hand. It calls
  `instagram_routes.dart`.
- There is no `reel_link.dart`. The M0 spike proved the in-DM reel viewer has no
  URL and exposes no permalink, so pinning a shortcode is impossible. Do not
  reintroduce shortcode parsing without new evidence.
- Notifications are in scope and specified (`SPEC.md` §12): local interception of
  Instagram's own notifications. The `lib/notifications/` tree holds the Dart
  side (opt-in, content mode); the interception itself is native
  (`NotificationInterceptorService` and a pure classifier). Notification
  tap-through must go through `instagram_routes.dart` and `UrlPolicy`, and the
  privacy boundaries in §2 still apply. No backend or push SDK is used.

---

## 4. Changing the DOM sanitizer

Instagram ships DOM changes constantly. When the UI leaks:

1. Reproduce on the emulator with the debug screen open (it shows the current
   URL and guard log).
2. Inspect via `chrome://inspect` (debug builds enable WebView debugging).
3. Add or fix the selector in `assets/css/hide_instagram_chrome.css` only.
4. If a node must be *removed* rather than hidden, add it to the removal list in
   `assets/js/guard_load.js`.
5. Bump the `sanitizer version` comment at the top of the CSS file and note the
   change in `PROGRESS.md` with the date.
6. Verify that a **failed selector does not break the page**. The sanitizer must
   never throw.

Prefer hiding via a stable attribute (`aria-label`, `role`, `href`) over
generated class names such as `x1i10hfl`. Generated classes change without
notice; semantic attributes usually survive.

---

## 5. Coding standards

- Dart 3, null-safe, `flutter_lints` clean. `flutter analyze` must report
  **zero** issues before a change is considered done.
- Format with `dart format`.
- Every file starts with a doc comment explaining **why it exists**, not what
  each line does. Every public class and method gets a doc comment.
- Prefer `const` constructors, `final` fields, and small widgets.
- No state-management package. `StatefulWidget` + `ValueNotifier` is enough.
  If you think you need more, raise it first.
- No `print`. Use the guard log / `debugPrint` behind `kDebugMode`.
- Keep changes surgical. Do not reformat, rename, or "clean up" files unrelated
  to the task.
- Comments explain intent and constraints. Do not narrate obvious code.

---

## 6. Testing requirements

Three layers, all must pass before a milestone is called complete:

| Layer | What it covers | Command |
| --- | --- | --- |
| Unit | `UrlPolicy`, route builders, settings, version. Fast, no device. | `flutter test` |
| Widget | Shell chrome, blocked notice, error view, back-button policy. | `flutter test` |
| On-device | Real Instagram behavior, reel focus mode, session persistence. | `flutter run` on the emulator, manual checklist in `SPEC.md` |
| Fixture | The real `BrowserScreen` wiring against `assets/test_site/`. No login. | `flutter test integration_test -d emulator-5554` |

Rules:

- Every new allow/block rule needs a unit test on **both** sides: the allowed URL
  and its near-miss blocked sibling (e.g. allow `/direct/inbox/`, block
  `/direct/new/` if that is not a message surface).
- Widget tests must not touch the network or the WebView platform channel. Inject
  a fake controller behind an interface if needed.
- Automated on-device tests use `assets/test_site/` served by
  `InAppLocalhostServer`, never the live Instagram site. Real Instagram is
  manual-only because it needs a login. The fixture origin is reachable only
  through `UrlPolicy.fixtureSite`; never add its host to the default policy.
- A manual test checklist lives in `SPEC.md`. Do not mark a milestone done
  without walking it.
- Notification work must add its own test coverage and a `SPEC.md` §10 checklist
  before implementation. Nothing in the current suite covers a notification
  service, permission flow, background delivery or tap-through.

### Bugs are expected

A green `flutter test` run and a walked checklist prove only that the paths those
touched still work. A change can regress a flow nobody re-ran — especially
transitions between states (signed out to signed in, session expiry, first launch
after an update) and anything that depends on Instagram's current URLs or DOM.

- Reproduce a reported bug before changing code. Capture the URL, the verdict and
  the layer that decided it; guessing at the fix is how a security boundary gets
  widened by accident.
- Record every open bug in `PROGRESS.md` §15 with its symptom, what was ruled out
  and how to reproduce it. Keep the entry when you fix it, and add the cause, the
  fix and the verification.
- When a fix needs a new allow rule, add the narrow path plus a unit test for it
  and its near-miss. Never widen the policy to `/direct/*` or `instagram.com/*`.
- If a state transition is not covered by a checklist item, add the item. The
  signed-out login path is one such gap today.

---

## 7. Documentation duties

Four files must stay true. Updating them is part of the definition of done, not
an optional extra.

- `SPEC.md` — behavior and acceptance criteria. Update when a rule or route
  changes.
- `PROGRESS.md` — completed milestones, known breakage, captured selectors,
  next step. Update at the **end of every work session**.
- `MENTAL_MAP.md` — plain-English explanation for a non-developer. No code, no
  packages, no jargon. Update when the wiring changes.
- `AGENTS.md` — this file. Update only when a rule changes.

`PROGRESS.md` is written for an agent with no memory of the previous session.
Assume it starts from zero and needs to know what works, what is untested, and
what to do next.

---

## 8. Out of scope — do not build

- Multiple accounts stored by us, or account switching UI
- Media download
- Native rendering of feeds, stories, or reels
- Anything that scrapes, caches, or proxies Instagram content
- Deep links into the app from outside
- Tablet or landscape-specific layouts
- iOS-specific work until an Android release exists

Push notifications were removed from this list on 2026-11-29 and are now in scope,
specified in `SPEC.md` §12 (local interception). See §2.9.

If a task seems to require one of the remaining items, stop and flag it.

---

## 9. Quick start

```bash
flutter analyze
flutter test
flutter run -d emulator-5554     # Android emulator only
```

Debug builds expose the debug screen (current URL, guard log, sanitizer report,
clear session). Release builds hide it entirely.
