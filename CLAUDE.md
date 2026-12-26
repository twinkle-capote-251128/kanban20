# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

A single-page IT Project Management Kanban board for a fictitious bank's internal IT PMO. The whole app is one file: `index.html` (inline CSS and JS). There is no build, lint or test tooling. To run it, open the file in a browser (double-click, no server). Don't add a bundler, framework or dependencies. `package.json` exists only to wrap git commands as npm scripts (`npm run git:status`, `git:add`, `git:commit -- -m "msg"`, `git:push`, `git:pull`); the remote is `origin` on branch `main`.

## Hard constraints (from the original spec)

- Vanilla HTML/CSS/JS only, in a single `index.html`. It must work from `file://`.
- No persistence: no localStorage, sessionStorage, IndexedDB or cookies. State is an in-memory JS object, and a refresh resets the board (the UI says so).
- No external resources: no CDN, web fonts or image files. Use the system font stack and inline SVG or Unicode glyphs.
- The only backend is FormSubmit's AJAX endpoint (`FORMSUBMIT_ENDPOINT`, a config constant at the top of the script). A failed request must never break the board; the card stays and a warning toast shows. Don't send the user's email or any personal details anywhere else.
- Don't use UOB's real logo or trademarks, and don't imitate any official UOB system. Keep the neutral "IT PMO" text wordmark. The palette is neon on dark (see the design-system section below), not the original blue. Task IDs use `UOB-ITPM-####`.
- Style rules: CSS custom properties, no `!important`, semantic HTML, a label on every input, visible focus rings, `aria-live="polite"` on the toast region. Use no `alert()`/`confirm()`: validation errors are inline and delete confirmation is an inline "Delete? Yes/No".

## Mission-control dashboard (immersive gaming HUD)

Between the header and the filter bar sits a dark neon "mission control" section (`.hud`): a completion ring, six big animated KPI boxes (Total, Backlog, In progress, Blocked, Done, Overdue), and two tabs (Timeline, Status). The whole app shares one neon-on-dark design system: the `--neon-*` tokens live on `:root`, and the generic tokens (`--ink`, `--surface`, `--line`, `--red`, `--amber`...) alias them, so the header, filters, columns, cards, pills, modal, form and toasts all follow it. Column accent colours come from `.column[data-status]` (`--cc`), card accents from `.card.p-*` (`--pc`). The user asked for the board UI to match the dashboard, so keep it consistent; don't reintroduce the old blue/white theme. Text on the dark surfaces must stay at least 4.5:1 (the Backlog heading uses the lighter `--ct` for that reason).

- `buildDashboard()` creates the static tile/bar markup once in `init()`. `renderDashboard()` (called from `renderBoard()`) only updates values, so CSS transitions on bars and the ring survive re-renders. `renderSummary()` = KPIs and ring (numbers animate via `animateNumber()`), `renderTimeline()` = tasks sorted by due date with a TODAY marker, `renderStatus()` = status mix, open tasks per priority, and per-project progress.
- The timeline list is rebuilt with `innerHTML`, and task text is user-controlled, so every value must go through `escapeHtml()`. The tiles and bars contain no task data.
- Tabs use the WAI-ARIA pattern (`initHudTabs`/`selectHudTab`, arrows/Home/End). Re-adding `.in` to a panel replays the bar animation.
- Motion lives in `@media (prefers-reduced-motion: no-preference)`, and `REDUCED_MOTION` makes `animateNumber()` set the final value at once.
- A "NEON//VAULT" gaming landing-page experiment was tried and rejected because it replaced the whole site. Don't redo that.

## IT-meeting reminder dialog and its hook

After a visitor has spent 10 seconds on the page (tab visible), a cute native `<dialog id="meetingDialog">` announces the next IT meeting: next Wednesday (the date is computed), `MEETING_NOTICE.time` (currently "10am"), Room 888, "Attendance is mandatory". Config is the `MEETING_NOTICE` constant at the top of the script; logic is `initMeetingReminder()`, called from `init()`. It opens once per page load, waits if another dialog is open, uses `textContent` only, and (like all motion) animates only when reduced motion is not requested. The requested time was written as "0am", assumed to mean 10am; change `time` if that is wrong.

Claude Code hooks can't observe website visitors, so the visit-time behaviour lives in `index.html`. The real hook is a guard rail: `.claude/settings.json` runs `.claude/hooks/verify-meeting-notice.ps1` after every Edit/Write/MultiEdit; it exits 2 with a message if `index.html` loses the dialog, the 10-second delay, room 888, the "Attendance is mandatory" text or the close button, so the edit gets fixed. If you change the notice on purpose, update the hook's checks too.

## IT assistant chatbot (RAG) and its hook

A fixed bottom-right widget (`#chatWidget`) opens a text chat panel (`#chatPanel`). It is a local retrieval chatbot with no LLM and no network: `chatCorpus()` rebuilds the documents on every question (static how-to notes, the IT-meeting notice, live board aggregates, one doc per task), `chatSearch()` ranks them with BM25, and `chatAnswer()` returns the top doc(s) as extractive text with a "Sources:" line. Aggregate docs (`kind: "sum"`) are indexed on a short `index` string, not their long text, and get a 1.25x score boost, so "what is overdue?" returns the live list rather than a generic note. All code sits between `// BEGIN IT-ASSISTANT` and `// END IT-ASSISTANT`; messages are written with `textContent` only.

Clicking the widget to open the panel speaks "Hi, I am your IT assistant. How can I help you?" (`CHAT_GREETING_SPEECH`, via `speechSynthesis`). Speech needs a user gesture, so nothing is spoken on page load; the panel has a mute toggle, and closing cancels speech.

Guard hook: `.claude/hooks/verify-chatbot.ps1` (registered in `.claude/settings.json` next to the meeting hook) exits 2 if the widget, panel, markers, greeting text or click-to-speak call disappear, or if the IT-ASSISTANT block gains `fetch`/XHR/WebSocket/beacon, storage APIs or `innerHTML`-style sinks. Change the greeting on purpose → update the hook too.

## Architecture

All state lives in one object, `state = {tasks, filters, ui, counter}`. `ui` holds transient interaction state (`movingId`, `deletingId`, `focus`).

- **Render pipeline.** `renderBoard()` is the only function that writes card and column DOM. It calls `applyFilters()` and `renderCard()` for each task, then `renderSummary()` for the header strip. Every action (`moveTask`, `deleteTask`, `addTask`, and filter changes) mutates `state` and then calls `renderBoard()`. Never edit card DOM directly.
- **Event delegation.** Clicks, `change` events from the Move select, and the drag events (`dragstart`, `dragover`, `dragleave`, `drop`, `dragend`) are all handled on `#board`, not on individual cards, because cards are rebuilt on every render.
- **Focus restore.** Re-rendering destroys the focused element, so actions set `state.ui.focus = {id, act}` and `renderBoard()` restores focus afterwards. New interactive controls on cards need to take part in this.
- **Escaping.** Cards are built as HTML strings, so every user-supplied value must go through `escapeHtml()`. Titles, assignees and projects are the free-text ones.
- **Dates.** Due dates are ISO `YYYY-MM-DD` strings compared lexically in local time (`todayISO`, `offsetDate`, `isOverdue`). Don't mix in UTC conversions such as `toISOString()`. Seed due dates are relative to today so the demo always has overdue tasks.
- **Add Task flow.** `handleSubmit` calls `validate`, then `addTask`, which adds the card at once (optimistic). `notifyNewTask` then posts to FormSubmit in try/catch/finally and shows a success or warning toast, and the submit button is re-enabled in `finally`. The form is in a native `<dialog>` with `novalidate`.
- **Form field access.** Use `byId("title")` etc., not `form.title`. `form.title` returns the form element's own `title` property, not the input.

## Testing

There is no test suite. To check changes without a GUI, run headless Edge against a scratch copy of `index.html` with a test script injected (stub `fetch`), and read the result with `--dump-dom`:

```
msedge.exe --headless --disable-gpu --user-data-dir=<temp dir> --virtual-time-budget=3000 --dump-dom file:///<path>/test.html
```

Keep scratch copies out of the project folder. Headless can't do real drag gestures, layout or the <768px stacking, so check those by hand in a browser.

## Config to change before real use

Replace `YOUR_EMAIL@example.com` in `FORMSUBMIT_ENDPOINT`. The first submission triggers a one-time FormSubmit activation email that must be confirmed before notifications are delivered.
