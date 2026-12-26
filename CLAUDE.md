# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

A single-page IT Project Management Kanban board for a fictitious bank's internal IT PMO. The whole app is one file: `index.html` (inline CSS and JS). There is no build, lint or test tooling. To run it, open the file in a browser (double-click, no server). Don't add a bundler, framework or dependencies. `package.json` exists only to wrap git commands as npm scripts (`npm run git:status`, `git:add`, `git:commit -- -m "msg"`, `git:push`, `git:pull`); the remote is `origin` on branch `main`.

## Hard constraints (from the original spec)

- Vanilla HTML/CSS/JS only, in a single `index.html`. It must work from `file://`.
- No persistence: no localStorage, sessionStorage, IndexedDB or cookies. State is an in-memory JS object, and a refresh resets the board (the UI says so).
- No external resources: no CDN, web fonts or image files. Use the system font stack and inline SVG or Unicode glyphs.
- The only backend is FormSubmit's AJAX endpoint (`FORMSUBMIT_ENDPOINT`, a config constant at the top of the script). A failed request must never break the board; the card stays and a warning toast shows. Don't send the user's email or any personal details anywhere else.
- Don't use UOB's real logo or trademarks, and don't imitate any official UOB system. Keep the neutral "IT PMO" text wordmark and the blue palette. Task IDs use `UOB-ITPM-####`.
- Style rules: CSS custom properties, no `!important`, semantic HTML, a label on every input, visible focus rings, `aria-live="polite"` on the toast region. Use no `alert()`/`confirm()`: validation errors are inline and delete confirmation is an inline "Delete? Yes/No".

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
