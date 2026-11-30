# SPEC.md

The behavior contract for Minimal Instagram. If the app and this document
disagree, one of them is a bug.

For change-handling rules see `AGENTS.md`. For current status see `PROGRESS.md`.
For a plain-English overview see `MENTAL_MAP.md`.

---

## 1. Product statement

Minimal Instagram is a Flutter app for Android that opens Instagram's website in
a WebView and exposes **Direct Messages only**. Every other Instagram surface is
either never reachable or bounces the user back to their inbox.

The app is a window, not a client. It does not reimplement Instagram, does not
store messages, and has no idea what the user's password is.

### Non-goals

- Home feed, Reels feed, Explore, Search, Shop, Notifications, Profile, Settings
- Story viewing (avatars and story rings are hidden)
- Account creation, account switching, multiple stored sessions
- Media download or offline caching
- Any Instagram API usage of our own
- iOS, desktop, or web support

Push notifications were a non-goal through v1 and were added to the roadmap on
2026-11-29. They are now specified as local notification interception; see §12.
The remaining non-goals stand.

---

## 2. Platforms

| Platform | Status |
| --- | --- |
| Android | Supported, tested on an API 37 emulator |
| iOS | Scaffolding only, untested, no commitments |
| Linux / macOS / Windows / Web | Out of scope; must not be used to validate behavior |

Minimum Android version follows Flutter's default. The target device class is a
phone in portrait orientation. Tablet and landscape layouts are out of scope; the
WebView simply stretches.

---

## 3. Screens and states

The app has exactly three user-facing surfaces plus one developer-only surface.

### 3.1 Browser screen (the app)

A full-screen WebView with a thin app bar above it.

- **App bar**: a black bar with a back button on the left, the app wordmark
  centered, and settings on the right. The debug screen (debug builds only) is
  reached by long-pressing the wordmark; there is no reload or debug button.
- **Settings** (bottom sheet): reels behavior, clear session, About/version.
- The WebView fills the rest of the screen. Instagram's own navigation bars are
  hidden by the sanitizer, so the app bar is the only chrome the user sees.

States the screen must handle:

| State | Trigger | Behavior |
| --- | --- | --- |
| Loading | Cold start, reload | Progress indicator over a neutral background |
| Ready | Page loaded | WebView in full view |
| Offline / network error | `onReceivedError` for the main frame | Full-screen message + Retry |
| Server error | 5xx on the main frame | Full-screen message + Retry |
| Blocked navigation | User hits a blocked route | Stay where they were + brief "Not available" notice |
| Reel/post focus | A single item is open | Focus banner with "Close" |
| Session expired | Instagram redirects to login | Login page, with a notice explaining why |

### 3.2 Settings

- **Reels behavior**: `Single reel` (default) or `Block reels`. Changing it takes
  effect immediately and is remembered across restarts.
- **Motion**: `Slide transitions` on/off (default on).
- **Notifications**: the local interception feature (§12) and its content mode
  (Sender + preview / Sender only / Generic). Off by default.
- **Clear session**: deletes cookies and site data, then returns to the login page.
- **About**: version, and a plain statement that this is an unofficial wrapper.
- **Debug info** (debug builds only): current URL, guard log, sanitizer report.

Settings persist across restarts. Only these small preferences are stored;
nothing about the user or the session is.

### 3.3 Debug info (debug builds only)

Reached by long-pressing the app wordmark in debug builds.

- Current URL and last 200 guard decisions
- Sanitizer report: how many nodes each rule matched in the last pass
- Selector version currently loaded
- Clear session, copy report to clipboard

This screen must be compiled out of release builds.

### 3.4 Login

There is no native login screen. The user logs in on Instagram's own page inside
the WebView. The app never reads, stores, or autofills credentials.

### 3.5 Motion

The inbox and a conversation live in the same WebView, and Instagram swaps them
with a client-side `pushState` that renders no transition, so the change is a
hard cut. The app adds one short cosmetic motion over that cut:

- entering a conversation slides in a dark "still loading" skeleton from the
  right, holds it a beat and slides it away to the left, masking the swap;
- returning to the inbox slides in a matching "still loading" inbox skeleton
  from the left, holds it, then slides it away to the right.

The direction comes from the URL path only — inbox-level `/direct/inbox` and
`/direct/requests`, thread-level `/direct/t/<id>` — through
`lib/navigation/dm_transition.dart`. Query strings and fragments are ignored.

The skeleton is a **static picture**, not a shimmer. It is built once, cached in
a repaint boundary, and only translated. That is a deliberate performance
feature, not a visual detail: Flutter's Android platform-view path pays a
synchronization cost on every frame in which Flutter content animates above the
WebView, and the old full-screen `ShaderMask` forced an extra offscreen pass on
every one of those frames. The shimmer was removed in the 2026-11-29 performance
pass; in the second pass the fade was replaced by a slide-out, so the whole
motion is now transform-only and there is no `Opacity`/offscreen pass at all. The
hold between the slide-in and the slide-out is also tick-free — the animation
controller is parked — so the WebView gets the phone to itself while the page
settles. See `PROGRESS.md` §19.

This is **cosmetic and best effort**, like the sanitizer (AGENTS.md §2.7). It
never decides navigation, never blocks input, and a missing or ambiguous signal
simply means no animation; `UrlPolicy` remains the only guarantee. It is
controlled by **Settings → Motion → Slide transitions** and is always suppressed
when the operating system asks for reduced motion.

---

## 4. Route policy

This table is the contract implemented by `lib/navigation/url_policy.dart`. Any
host or path not listed as allowed is **blocked**. Deny by default.

### 4.1 Decision types

| Decision | Meaning |
| --- | --- |
| `allow` | Navigate normally |
| `redirect` | Load a different URL instead (used for `/` and legacy DM paths) |
| `block` | Cancel the navigation and stay on the current page, with a notice |
| `external` | Cancel the navigation silently; never hand off to another app |

### 4.2 Hosts

| Host | Rule |
| --- | --- |
| `instagram.com`, `www.instagram.com`, `m.instagram.com` | Evaluated by path (below). `m.` is normalized to `www.` |
| Any other host | `block` |

Sub-resource hosts (CDNs, image and video servers) are untouched — they are not
top-level navigations, and blocking them would break the page.

### 4.3 Paths

| Path | Decision | Notes |
| --- | --- | --- |
| `/` | `redirect` → `/direct/inbox/` | Match on **path only**; post-login lands on `/?deoia=1` (observed in M0) |
| `/direct/inbox/` | `allow` | The app's home |
| `/direct/inbox` | `allow` | Instagram omits trailing slashes sometimes |
| `/direct/t/<threadId>/` | `allow` | A conversation |
| `/direct/requests/` | `allow` | Message requests are still DMs |
| `/direct/new/` | `block` | Recipient search; deferred, see §4.5 |
| `/accounts/login/` (+ variants) | `allow` | Needed to sign in |
| `/accounts/password/reset/` | `allow` | Needed to recover |
| `/auth_platform/` + any sub-path | `allow` | Login and 2FA hand-off. Allowed as a prefix: the sub-route names change (`codeentry` in M0, `afad` on 2026-11-23). Denying one breaks sign-in for 2FA accounts. See `PROGRESS.md` §15 B1 |
| `/accounts/two_factor/`, `/challenge/` | `allow` | Needed to pass Instagram's own checks |
| `/consent/` | `allow` | Cookie consent interstitial, shown once. Observed on a cold start (2026-11-23); blocking it leaves a blank page |
| `/accounts/signup/`, `/accounts/emailsignup/` | `block` | Account creation is out of scope |
| `/accounts/edit/`, `/accounts/logout/` | `block` | Profile editing and IG-initiated logout |
| `/reel/<code>/`, `/reels/<code>/` | conditional | Single-item mode only, see §5 |
| `/p/<code>/` | conditional | Single-item mode only, see §5 |
| `/reels/`, `/explore/`, `/explore/tags/…` | `block` | Feeds |
| `/stories/…`, `/stories/highlights/…` | `block` | Stories |
| `/accounts/activity/`, `/your_activity/`, `/settings/` | `block` | Account surfaces |
| `/api/…` and any navigated XHR endpoint | `block` | Never let the WebView *navigate* to JSON |
| Everything else | `block` | Deny by default |

### 4.4 Schemes

Anything that is not `http` or `https` is `external` and is always cancelled:
`intent://`, `instagram://`, `fb://`, `market://`, `mailto:`, `tel:`,
`whatsapp://`, `tg://`. The app never opens another application.

### 4.5 Deliberate restrictions (v1)

- **No new-conversation composer.** `/direct/new/` is blocked because it surfaces
  a global user search. Lifting this is a product decision, not a bug fix.
- **No Instagram login with Google or Facebook.** Those flows hand off to
  third-party identity pages that either block WebViews or leave our allowlist.
  Username + password only.
- **No logout from Instagram's UI.** Use Settings → Clear session.

### 4.6 Enforcement scope

The policy applies to **main-frame navigations only**: page loads, history
changes and in-page link clicks that replace what the user is looking at.
Sub-resource requests (images, video, scripts, XHR) and subframe navigations are
not policed.

This is safe because an iframe that navigates the top frame produces a new
main-frame navigation, which is judged normally. Subframes that stay subframes
cannot show the user a surface, so blocking them would break Instagram (login
and media playback in particular) without adding protection.

The rule is enforced in all three layers; see `PROGRESS.md` §9.

### 4.7 Surfaces with no URL

Instagram renders a few surfaces without changing the address. UrlPolicy is
blind to them by construction:

- the in-DM reel viewer (§5);
- the sign-up flow opened from the login page's "Create new account" control.

The sign-up control is a `div[role="button"]` with a React handler; the address
stays on `/accounts/login/` and no history entry is created (verified
2026-11-23). The in-page guard refuses the control on click, Enter and
pointer-down, using its `aria-label`. If the sign-up surface appears anyway, a
load-time backstop reloads the login page.

This is **best effort**, like the reel guard. Sign-up remains out of scope
(§4.5), and the URL rules still cover every address that exists.

---

## 5. Single-item viewing (reels and posts)

A DM can contain a shared reel or post. Tapping it must show **that one item and
nothing else**. Two modes, chosen in Settings.

### 5.1 Mode A: Single reel (default)

> **Revised after the M0 spike.** The original design assumed a reel link could
> be pinned by shortcode and that the viewer would reveal its URL. Neither is
> true. Verified: opening a reel from a DM produces **no URL change**, no
> history event, no dialog role, and no permalink for the active reel in the DOM.
> Focus mode is therefore structural, not URL-based. See `PROGRESS.md` §2.5.

1. The user taps a reel in a DM. The viewer opens as a full-screen overlay over
   the thread. It creates **no URL and no history entry**, so nothing below is
   URL-based.
2. The guard detects the viewer by looking for a `<video>` that covers at least
   60% of the viewport width and 50% of its height, and intersects the viewport.
   It is checked every 600 ms and on `DOMContentLoaded`.
3. **Two viewer shapes have been observed** and both are handled:
   - *Carousel*: three slides in one scroll container (the M0 spike shape). The
     guard hides every sibling slide around the active video, so `scrollHeight`
     equals `clientHeight` and there is nothing to scroll to.
   - *Single video*: one full-screen video with no scrollable ancestor
     (observed 2026-11-18). There are no slides to collapse; the guard freezes
     the video's own box instead.
4. The freeze blocks movement, not taps: a document-level capture `touchmove`
   handler calls `preventDefault`, and the container gets `touch-action: none`
   and `overscroll-behavior: contain`. A carousel also gets `overflow: hidden`.
   Taps must keep working so the user can use Instagram's own controls.
5. The check re-runs on every tick, because React may re-add slides or rebuild
   the overlay. Hidden siblings stay hidden for as long as the viewer is open.
6. A banner appears: "Single reel · Close".
7. Closing reloads the page underneath, which removes the overlay and returns to
   the same DM thread. Instagram's viewer has no close control the app can rely
   on, so the reload is the contract. Scroll position is not preserved; the
   thread reopens at its normal (latest-message) position.
8. Android back while the reel is open closes the reel; it does not leave the
   thread.

The guard reports `open`, `closed`, `blocked` (Mode B) and `freeze-failed`. If
the overlay is still visible 2 seconds after first detection and the freeze has
not been applied, the app treats focus mode as unreliable: it leaves the viewer
and shows "Reels aren't available in this mode". A transient failure while the
overlay is still mounting is normal and does not count.

### 5.2 Mode B: Block reels

Instagram does not expose the reel's permalink in the message DOM, so Mode B
cannot pre-screen every reel. It works on the same detection as Mode A: when the
viewer is detected, it is immediately closed and a notice is shown, and the
thread is restored. This is the guaranteed-safe option and must always work.

### 5.3 Honest limitation

Mode A is **best effort**. Instagram's viewer is a client-side overlay with no
address of its own, and its DOM is not a public contract. We defend with
structural collapse (when there is a carousel), gesture freezing, and re-checking
on every tick, but we cannot guarantee that a determined user on a future
Instagram build cannot reach a second reel. This is recorded here and in
`PROGRESS.md`, and Mode B exists precisely because of it.

What M5 actually verified on device (2026-11-18, Mode A): the overlay opened, the
banner appeared, swiping up and down neither advanced to another reel nor closed
the viewer, "Close" returned to the thread, and Android back left the reel
without leaving the thread. Two limitations are known and accepted:

- The viewer sometimes mounts a single video rather than a carousel. In that
  shape there is nothing to collapse, so the guarantee is weaker: only gestures
  are blocked. The `[mi-reel]` console log records which shape was seen.
- A viewer that Instagram renders outside the reach of the document-level touch
  handler (for example inside a closed shadow root) would not be frozen. None has
  been observed; Mode B remains the answer if one appears.

---

## 6. Interaction rules

### 6.1 Back button

Android back must never exit the app from a deep page, and must never reveal a
blocked surface.

```
if (reel/post focus is active)      -> exit focus, return to thread
else if (WebView canGoBack and
         current URL is a thread)   -> goBack()
else if (current URL is not inbox)  -> load inbox
else                                -> exit the app
```

### 6.2 Blocked-navigation feedback

Blocking is silent by default except for a short, non-blocking notice
("Not available in Minimal Instagram"). Repeated blocks within 2 seconds collapse
into one notice so the user is not spammed.

### 6.3 Pull to refresh

Not implemented. There is no reload button; the page reloads only on
app-initiated events (for example a reels-preference change).

### 6.4 Links opening new windows

`target="_blank"` and `window.open` are denied. No secondary WebView is ever
created.

---

## 7. Session behavior

- Cookies and site data live in the WebView's own store. The app does not read
  them.
- A session survives app restarts and app upgrades.
- On cold start: if a session exists, land on `/direct/inbox/`; otherwise land on
  `/accounts/login/`. Redirecting `/` handles this naturally.
- Instagram may invalidate a session at any time; the app must not crash or loop.
  The login page is always an allowed destination.
- "Clear session" deletes cookies and site data, then loads the login page.
  It must confirm first.

---

## 8. Cosmetic sanitizer

Instagram's own navigation, stories tray, and extraneous chrome are hidden.

> **Scope reduced by the M0 spike.** DM pages render **no global navigation at
> all** — they are already full-screen messaging interfaces. The bottom nav only
> exists on the feed, which this app never loads. On a DM page,
> `div[role=navigation]` is Instagram's own DM top bar (Back / New message) and
> **must not be hidden**. See `PROGRESS.md` §2.3.

- All selectors live in `assets/css/hide_instagram_chrome.css`, except removal
  rules in `assets/js/guard_load.js`.
- Hiding is cosmetic. It must never be the only thing preventing access to a
  surface; that is `UrlPolicy`'s job.
- If a selector stops matching, the app must remain usable. The sanitizer never
  throws and never blocks page load.
- The sanitizer is versioned. Changing it requires a `PROGRESS.md` entry.
- Only semantic attributes (`role`, `aria-label`, `href`, `name`) may be used as
  selectors. Instagram's generated class names are content-hashed and change on
  every deploy.

What is hidden in v1:

| Element | Treatment |
| --- | --- |
| Global bottom nav | **Hidden structurally where it renders.** DM pages never render it; the standalone post page (`/p/<code>/`) does. It has no semantic attribute, so `guard_load.js` finds the fixed wrapper around its `/explore/` and `/reels/` links and hides that wrapper. UrlPolicy already refuses those destinations |
| Stories tray / story rings | Hide where present; not observed on DM pages in M0 |
| "New message" pencil (`a[href$="/direct/new/"]`) | **Hidden.** The composer is deliberately blocked (§4.5); leaving a button that always refuses is a dead end |
| "Open in app" banners and install prompts | Hidden structurally where present (the post page renders a "Use the app" banner) |
| Cookie consent | Shown once, never auto-accepted; hidden after the user answers |
| Notes tray and call buttons | **Left visible** (explicit product decision) |
| Sender avatars / profile links | Left visible; navigation is blocked by `UrlPolicy` |

The sanitizer is loaded at document start as part of the same injected bundle as
the navigation guard, so there is no flash of unfiltered chrome. It exposes
`window.__miSanitizerReport()`, which the debug screen prints: sanitizer version,
whether the stylesheet is injected, and the live match count for every selector
parsed out of the CSS file. The report is generated from the CSS text itself, so
it cannot drift from the stylesheet.

A selector that matches nothing on the current page is normal, not a failure: the
rules are written for any DM page, and no single page contains every element.

---

## 9. Milestones

Each milestone is shippable on its own and must pass its acceptance criteria
before the next one starts.

### M0 — Feasibility spike

Throwaway single screen that loads Instagram and reports what the DOM looks like.

**Acceptance:** login page renders in the WebView; a real password login
succeeds; `/direct/inbox/` renders; a DM thread renders; the DOM probe reports
the navigation, stories, and dialog selectors; we know whether opening a reel
from a DM changes the URL. Findings recorded in `PROGRESS.md`.

### M1 — Skeleton and pure core

Project structure, `UrlPolicy`, `InstagramRoutes`, and their tests. The
`ReelLink` / shortcode parser planned here was dropped in M5: the in-DM viewer
has no permalink. No WebView behavior yet.

**Acceptance:** `flutter analyze` clean; `flutter test` covers every row of §4.3
including near-miss URLs; no Flutter imports inside `lib/navigation/`.

### M2 — Enforcement

WebView host with the URL policy wired into navigation, history changes, and a
document-start click guard. Blocked notice, error view, back button, reload.

**Acceptance:** manual checklist §10.1 passes; attempt to reach feed, explore,
profile, settings, and an `instagram://` link — each is refused and the user
stays put.

### M3 — Sanitizer

Chrome hiding via CSS and the load-time guard, with a matching report.

**Acceptance:** manual checklist §10.2 passes; the sanitizer report lists every
selector in the stylesheet with a live match count and reports the stylesheet as
injected; disabling the CSS file does not break navigation.

### M4 — Login and session

Landing redirect, session persistence, expired-session recovery, clear session.

**Acceptance:** manual checklist §10.3 passes, including a full app kill and
relaunch.

### M5 — Single-item focus mode

Shortcode extraction, focus mode, escape detection, return to thread, and the
Mode B fallback.

**Acceptance:** manual checklist §10.4 passes in Mode A; Mode B blocks reels
completely; `PROGRESS.md` records whichever Mode A guarantees did not hold.

### M6 — Settings, debug, polish

Settings persistence, debug screen, app label, release manifest permissions,
release build smoke test.

**Acceptance:** a release build runs the manual checklist §10.5; debug screen is
absent from release; `INTERNET` permission present in the merged release
manifest; the reels choice survives a cold start; the app label reads
"Minimal Instagram".

### M7 — Automated regression

Local fixture site emulating Instagram routes, served by `InAppLocalhostServer`,
driven by an integration test.

**Acceptance:** `flutter test integration_test` passes on the emulator;
`flutter analyze` and `flutter test` clean; all four documents current.

### M8 — Motion

A cosmetic motion between the inbox and a conversation so the WebView's hard
`pushState` cut feels alive. Entering a conversation slides in a "loading"
skeleton, holds it a beat and slides it away; leaving it slides in a matching
"loading" inbox skeleton and does the same in reverse. Direction is derived from
the URL; the route policy is unchanged.

2026-11-29 performance passes (**optimization features, not bug fixes**): the
skeleton became static (the shimmer was removed), the hold became tick-free, and
load progress no longer rebuilds the WebView. The fade was then replaced by a
slide-out, so the motion is transform-only. See `PROGRESS.md` §19.

**Acceptance:** manual checklist §10.6 passes; `flutter analyze`, `flutter test`
and `flutter test integration_test` clean; the animation is suppressed by the
setting and by the system reduce-motion flag; no new dependency is added; the
skeleton contains no `ShaderMask`, no `Opacity` and no repeating ticker, and the
motion is judged on a **profile** build (a debug build is not a fair smoothness
test).

### M9 — Header refinement

The app bar is the only native chrome the user sees, so it must read as a native
app bar rather than a window onto Instagram. The first pass landed on 2026-11-25:
a black bar with the title centered, a back button on the left and settings on
the right, with the debug screen moved to a title long-press. On 2026-11-29 the
text title was replaced by the supplied wordmark art: `assets/images/wordmark.png`
rendered 40dp tall, with the debug long-press moved onto the image.

**Acceptance:** `flutter analyze` and `flutter test` clean; the wordmark renders
centered and sharp on the emulator; screen readers still announce "Minimal
Instagram"; in debug builds a long press on the wordmark opens the debug screen,
and release builds attach no gesture.

M9 is accepted as of 2026-11-29. UI/UX work is paused and will be revisited
later; the next feature is push notifications.

### M10 — Push notifications (local interception)

Notify the user when a new Direct Message arrives, without requiring the app to
be open. The mechanism is local notification interception — the app reads the
notifications Instagram's native Android app posts, suppresses engagement noise,
and re-posts messages as its own notifications. The full specification is in
§12.

**Acceptance:** the §12.7 criteria, the §10.7 manual checklist, and no new
third-party dependency. `flutter analyze`, `flutter test`, the Kotlin classifier
tests and `flutter test integration_test` must all be clean.

---

## 10. Manual test checklists

Run these on the Android emulator, on a real account, before marking a milestone
complete. Real Instagram is manual-only because it requires a login.

### 10.1 Navigation (M2)

- [ ] Cold start lands on the inbox, not the feed
- [ ] Tapping a thread opens it
- [ ] Editing the URL is impossible, but an injected navigation to `/` lands on the inbox
- [ ] Injected navigation to `/explore/` is refused and the page does not change
- [ ] Injected navigation to `/reels/` is refused
- [ ] Injected navigation to a profile (`/<username>/`) is refused
- [ ] Injected navigation to `/accounts/edit/` is refused
- [ ] An `instagram://` link does nothing and no other app opens
- [ ] Back from a thread returns to the inbox
- [ ] Back from the inbox exits the app

### 10.2 Sanitizer (M3)

- [ ] Inbox shows no bottom navigation and no left sidebar
- [ ] Inbox shows no stories tray or story rings
- [ ] The "New message" pencil is not visible in the inbox or in a thread
- [ ] The space where the pencil was does not leave a visible gap
- [ ] Inbox shows no "Open in app" or install banner
- [ ] Thread shows no top-level feed icons in the app bar area
- [ ] Debug → Sanitizer reports `styleInjected: true` and lists the stylesheet's
      selectors with their match counts (a count of 0 is normal on a page that
      has no such element; -1 means an invalid selector), plus `chromeHidden`
      (0 on DM pages, 2 on a post page with the tab bar and install banner)

### 10.3 Session (M4)

- [x] **Sign in from a signed-out state and land on the inbox** (walked
      2026-11-23; B1 fixed, see `PROGRESS.md` §15)
- [x] Log in with username + password; 2FA works if enabled
- [x] Kill the app from the task switcher, relaunch: still logged in, on inbox
- [x] Clear session returns to login and does not keep the old page in history
- [ ] An expired session lands on login without a crash or redirect loop

The first item separates two different things that M4/M5/M6 testing conflated:
staying signed in, and getting signed in. Every device walk in M5 and M6 started
from an existing session, so this transition was never exercised after the M6
sign-up guard and consent rule landed. It produced B1: Instagram's two-factor
step had moved from `/auth_platform/codeentry/` to `/auth_platform/afad/`, and
deny-by-default cancelled it. The whole `/auth_platform/` subtree is now allowed;
the cause and the verification are in `PROGRESS.md` §15, B1. Treat any other
unexercised transition as equally suspect.

The clear-session path was walked on 2026-11-23. Two details belong in the
record: after clearing, Instagram first shows its cookie-consent page again
(cookies were deleted), and declining it lands on the login page. Pressing back
from login does not reveal the old thread (history was cleared); it reloads the
login page. A cold restart stays on login.

Expiry was not observed in a real session; the code path is unit-visible but the
device checklist item stays open until it happens or is simulated deliberately.

### 10.4 Single item (M5)

- [x] Open a reel from a DM: it plays, and it is the only reel reachable
- [x] Swiping up does not advance to another reel
- [x] Swiping down does not dismiss the viewer
- [x] The "Single reel · Close" banner appears over the viewer
- [x] Closing returns to the same thread (scroll position resets to the bottom)
- [x] Android back while the reel is open leaves the reel, not the thread
- [x] Keyboard/media "next" affordances are absent or inert
- [ ] Open a post from a DM: it is visible and does not open a feed
- [x] Mode B: tapping a reel shows a notice and nothing opens
- [x] The app is not stuck in focus mode after a network error or
      background/foreground cycle

Checked items were walked on `emulator-5554` on 2026-11-18 and 2026-11-23.
"Keyboard/media next" was checked by sending `KEYCODE_MEDIA_NEXT`,
`KEYCODE_DPAD_DOWN` and `KEYCODE_PAGE_DOWN` while a reel was open: the reel did
not change and the viewer stayed open.

The post item is still open because the test thread has no post attachment. A
standalone `/p/<code>/` page was verified separately: it renders as a single
"Post" view with no feed, and the global tab bar and install banner are now
hidden (sanitizer v2). The DM-attachment path itself has not been walked.

### 10.5 Release build (M6)

- [x] `flutter build apk --release` succeeds
- [x] The APK installs on a clean emulator; the launcher label reads
      "Minimal Instagram"
- [x] Cold start reaches Instagram (proves `INTERNET` is in the release manifest)
- [x] No debug button and no guard/sanitizer screens in the release build
- [x] A blocked route shows "Not available in Minimal Instagram"
- [x] Tapping "Create new account" on the login page stays on the login page
- [x] Settings → Reels choice survives a cold restart
- [x] Clear session from the release build returns to the login page

Checked on device on 2026-11-23; see `PROGRESS.md` §14. The first run failed the
"Create new account" item: the sign-up flow is rendered client-side with no URL
and slipped past the URL layers. It is now refused by the in-page guard, with a
reload backstop.

### 10.6 Motion (M8)

- [ ] Opening a conversation slides in a dark "loading" skeleton, holds it, then slides it out
- [ ] Going back to the inbox slides in a dark "loading" inbox skeleton, holds it, then slides it out
- [ ] The skeleton is a still picture (no shimmer); it slides in, holds, slides out
- [ ] Reloading a page does not play the transition
- [ ] Settings → Motion → Slide transitions off makes both directions instant
- [ ] With the phone's "remove animations" setting on, both are instant
- [ ] The transition never blocks a tap and never leaves the page offset
- [x] In a profile build, opening and closing a conversation stays smooth
      (accepted on the S23, 2026-11-29)

The performance pass (2026-11-29) must be judged with `flutter run --profile` or
a profile APK. A debug build runs Dart through the JIT and is not a fair
smoothness test. The smoothness item above was accepted on the S23; the
behavioral items remain available for a later full walk.

### 10.7 Notifications (M10)

Requires the Instagram app installed and logged in on the emulator, and a second
account to trigger activity against the test account.

- [ ] Settings shows a Notifications section, off by default
- [ ] Enabling it prompts for notification access and opens the system setting
- [ ] On Android 13+ it also requests `POST_NOTIFICATIONS`
- [ ] A new DM produces a Minimal Instagram notification showing sender + preview
- [ ] Content modes Sender only and Generic change the notification as specified
- [ ] A like / follow / comment produces no Minimal Instagram notification, and
      Instagram's own engagement notification is suppressed
- [ ] A message request produces a notification
- [ ] A voice/video call produces a notification
- [ ] Tapping the notification opens the app on the inbox (through `UrlPolicy`)
- [ ] The feature and its content mode survive a reboot
- [ ] Turning the feature off stops the re-posting

---

## 11. Known limitations

1. **Reels focus mode is best effort** (§5.3). The viewer has no URL of its own,
   so it cannot be regulated by the route policy at all. Mode B exists for this
   reason.
2. **The client-side sign-up flow is blocked best-effort** (§4.7). It renders
   inside the login page without a URL; the app refuses its labelled controls and
   reloads if the surface still appears. A changed label or marker can defeat the
   DOM layer.
3. **DOM-dependent hiding breaks when Instagram ships a redesign.** The app stays
   usable; some chrome may reappear until selectors are updated.
3. **Google and Facebook login do not work** inside a WebView.
4. **Instagram may challenge an unfamiliar login.** This is Instagram's security
   system, not an app bug.
5. **Push notifications require the Instagram app.** The next planned feature is
   specified (§12) and in progress: it intercepts the notifications Instagram's
   native app posts. Until it ships, and for users who do not have the Instagram
   app installed, new messages still require opening Minimal Instagram.
6. **Voice and video calls may not work** inside a WebView (camera/microphone
   permissions and WebRTC support). Their buttons are left visible by design;
   whether they function is a known unknown recorded in `PROGRESS.md`.
7. **Session invalidation is outside our control.** Instagram can log the user
   out at any time.

---

## 12. Push notifications — local interception

**Status: specified 2026-11-30.** The delivery mechanism is decided: the app
intercepts the notifications that Instagram's native Android app posts, suppresses
the ones that are not messages, and re-posts the useful ones as its own
notifications. No backend, no push SDK, no network calls of our own, and no new
third-party dependency.

### 12.1 How it works

1. The user installs the Instagram app alongside Minimal Instagram and keeps
   Instagram's notifications enabled. Instagram posts a notification whenever
   something happens (a DM, a like, a follow, a call, …).
2. A native `NotificationListenerService`
   (`android.service.notification.NotificationListenerService`) in Minimal
   Instagram is woken by the system on every posted notification. It checks the
   posting package first and ignores everything that is not
   `com.instagram.android`.
3. For an Instagram notification it reads only the fields needed to decide and to
   display: title, text, sub-text, big text, category, channel id/name and any
   extra that carries a thread id. Nothing is written to disk, logged in release,
   or sent anywhere.
4. A pure classifier puts the notification into one of three kept buckets (direct
   message, message request, call) or the dropped bucket (every engagement or
   announcement type). Unknown types are kept — the classifier fails open.
5. For a kept notification the service posts Minimal Instagram's own notification
   (default content: sender + preview), and only after that post succeeds does it
   cancel Instagram's original (via `cancelNotification(key)`, the non-deprecated
   API). This ordering means a crash, or a missing `POST_NOTIFICATIONS`
   permission, leaves Instagram's notification in place rather than losing the
   message. Cancelling the original is controlled by **Settings → Notifications →
   Hide Instagram's notifications**, on by default; when off, Instagram's
   notifications are left untouched.
6. Tapping the notification opens Minimal Instagram on the inbox, through
   `instagram_routes.dart` and `UrlPolicy` like every other navigation. If a
   thread id is ever reliably available it may open the thread directly; the
   inbox is the guaranteed fallback.

### 12.2 Privacy boundary

- The service is technically handed every app's notifications. It reads each
  notification's package name and discards everything that is not Instagram
  **before reading any content**. Non-Instagram notifications are never
  inspected.
- Instagram notification text (sender and preview) is read **transiently, in
  memory only**, to classify it and render the replacement. It is never written
  to disk, never logged in release builds, and never transmitted. The "no network
  calls of our own" rule (`AGENTS.md` §2.5) is unchanged and unexercised: this
  feature makes no network call.
- The app still never sees credentials and never reads the WebView session
  (§7). The WebView session is not involved in any step.
- The user is in control: the feature is **off by default**, and enabling it
  requires granting the system "Notification access" permission and (on
  Android 13+) the `POST_NOTIFICATIONS` permission. Signing out of Instagram or
  clearing the session has no effect on the listener's permissions.

### 12.3 Notification content

The replacement notification shows one of three forms, chosen in Settings →
Notifications:

| Mode | Content |
| --- | --- |
| Sender + preview (default) | Sender name and the message preview |
| Sender only | Sender name and "New message" |
| Generic | "New message" with no sender |

The default is **Sender + preview**. The notification is posted with private
visibility and no more detail than the chosen mode, so the lock screen never
shows more than the user selected.

The re-post is **silent** (channel importance low: no sound, no heads-up, still
visible in the shade). Instagram's own sound fires before a listener can cancel
it, so a sounding re-post would ring twice; Instagram's notification sound is
the single alert.

### 12.4 Filter policy

- **Kept:** direct-message notifications, message-request notifications, and
  voice/video call notifications.
- **Dropped (cancelled, not re-posted):** likes, comments, follows, mentions,
  story replies, live videos, reels, reminders, and any other engagement or
  announcement notification.
- **Fail open.** A notification the classifier cannot place in a dropped bucket
  is kept and shown. The costly failure is dropping a real message, so the
  classifier only drops when it is confident; it never guesses a DM away.

The filter is **best effort**, the same honest status as the DOM sanitizer
(`AGENTS.md` §2.7). Instagram's notification channels, categories and text are
not a public contract and can change. A wrong classification degrades to either a
noisy notification (annoying) or, if Instagram renames the DM channel, a missed
message — the latter is why the classifier fails open. This limitation is
recorded in `PROGRESS.md`.

The observed discriminator (spike, 2026-11-30) is the notification `channelId`
(`ig_direct` for messages, `ig_direct_video_chat` for calls, `ig_likes` /
`ig_highlights` / `ig_heads_up_comments` for engagement) plus a
`com.instagram.android.igns.logging.push_category` extra, which separates a real
message (`direct_v2_text`) from "liked your message" (`direct_v2_user_reaction`).
The concrete field inventory lives in `PROGRESS.md` §20.

### 12.5 Dependencies and permissions

- `BIND_NOTIFICATION_LISTENER_SERVICE` — declared on the service; grants the
  ability to receive notifications once the user enables it in system settings.
- `POST_NOTIFICATIONS` — runtime permission on Android 13+ (API 33) for posting
  our own notification. Requested only when the user enables the feature.
- Two silent notification channels ("Messages" and "Calls") on Android 8+
  (API 26), created at low importance so the re-post never sounds.
- **No new third-party dependency.** Everything is Android framework API plus a
  small platform channel owned by the app. `AGENTS.md` §2.6 needs no package
  justification because no package is added.

### 12.6 Lifecycle and edge cases

- **Off / default.** The feature ships disabled. Until the user opts in, the
  listener is registered but does nothing, and no permission is requested.
- **Permission denied.** If "Notification access" is off, the listener never
  fires and the setting reports the feature as not enabled. If
  `POST_NOTIFICATIONS` is denied, the listener still classifies but never cancels
  Instagram's original (it cannot post a replacement), so messages are not lost.
- **Reboot / process death.** Android re-binds the listener after reboot and
  after the process is killed; the notification-access grant persists. No
  background service is kept alive, so there is no battery cost.
- **Doze / offline.** The listener is event-driven and needs no network; Doze
  does not prevent delivery because Instagram posts the notifications.
- **Sign-out / session expiry.** Unrelated to the listener. If the session ended,
  the app still opens on the login page; the notification simply opens the app.
- **Bursts.** Multiple Instagram notifications for one conversation are collapsed
  into one replacement where the platform groups them; otherwise each is shown
  and a tap still opens the inbox.
- **Force-stop.** Force-stopping the app also stops the listener until the user
  next opens the app; this is Android's standard behavior, documented rather than
  worked around.
- **Ongoing notifications.** A ringing call is `FLAG_ONGOING_EVENT` and cannot be
  cancelled by a listener, so it is left alone (not re-posted, to avoid a
  duplicate). The "missed call" that follows it is a normal notification and is
  re-posted and cancelled like any message.
- **Hide Instagram's notifications (off).** When the user turns this setting off,
  no Instagram notification is cancelled: engagement shows from Instagram as
  before, and a message shows both Instagram's copy and ours.

### 12.7 Acceptance (M10)

- `flutter analyze` clean; `flutter test` green (unit + widget); the Kotlin
  classifier's unit tests green; integration tests green.
- On device (manual, real account): enabling the feature walks the
  notification-access and `POST_NOTIFICATIONS` flows; a DM produces a Minimal
  Instagram notification with the chosen content; a like/follow produces none;
  tapping the notification opens the inbox; the setting survives a restart. See
  §10.7.
