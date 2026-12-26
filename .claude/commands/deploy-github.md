---
description: Scan for secrets, push to GitHub, write README, set up Pages + Actions CI/CD, and fill in the repo About section
argument-hint: <github repo URL, e.g. https://github.com/OWNER/REPO.git>
---

Deploy this project to GitHub. The repo URL is: $ARGUMENTS

If `$ARGUMENTS` is empty, ask the user for the repo URL and stop until they give it. Work through the steps in order. The sensitive-data scan runs first on purpose: nothing may be pushed before it passes. After each step, report in one line what was done.

## Setup checks

- Make sure `git` and `gh` (GitHub CLI) are on PATH. On Windows, `C:\Program Files\Git\cmd` and `C:\Program Files\GitHub CLI` may need adding to PATH for this session. If `gh` is missing, offer `winget install --id GitHub.cli -e`. Run `gh auth status`. If not signed in, tell the user to run `gh auth login` in a normal terminal and stop.
- Parse OWNER and REPO from the URL. Confirm the repo exists with `gh repo view OWNER/REPO`. If it doesn't, ask before creating it, and ask whether it should be public or private.
- Pages is only free for public repos on most plans. Tell the user the site will be public.

## 1. Scan for sensitive data (before anything is pushed)

Everything pushed to a public repo and published on Pages is world-readable, including git history. Check all tracked and to-be-tracked files (`git ls-files` plus untracked files not in `.gitignore`):

- Email addresses, phone numbers, personal names and usernames beyond the repo owner. In particular, `FORMSUBMIT_ENDPOINT` in `index.html` must stay as the placeholder `YOUR_EMAIL@example.com`. A real email there would be public in the page source.
- API keys, tokens, passwords, private keys and `.env` files. Search for patterns such as `api[_-]?key`, `secret`, `token`, `password`, `BEGIN .* PRIVATE KEY`, `AKIA`, `ghp_`, `sk-`.
- Local paths or machine names (`C:\Users\...`), internal URLs, and IP addresses.
- Real bank branding or trademarks. The spec requires a neutral "IT PMO" wordmark and no real logo.
- Files that shouldn't be published: `.claude/settings.local.json`, scratch/test copies, profile folders, `node_modules/`, and private documents such as `.docx`/`.pdf` files (assessments, contracts). Make sure these are in `.gitignore` before any `git add -A`.
- Git history: run `git log -p` (or `git log --all --format=%ae`) and check committed author emails. If a personal email is in history, tell the user before pushing, since the fix means rewriting history.

If anything is found, list each finding with file and line, fix what's safe (e.g. add to `.gitignore`), and ask the user about the rest. Do not continue past a failed scan.

## 2. Create or edit the README

If `README.md` exists, edit it and keep content that is still accurate. Otherwise create it. Base it on the actual code and `CLAUDE.md`, not guesses. Include:

- Title, one-line description, and a note that it is a demo for a fictitious bank's IT PMO.
- A link to the live site (`https://OWNER.github.io/REPO/`) and a CI/CD status badge for the workflow.
- Features (4-column Kanban, drag and drop plus keyboard move, filters, summary strip, Add Task form).
- How to run locally (open `index.html`, no server).
- The FormSubmit setup: which constant to change and the one-time activation email. Note that a public repo must keep the placeholder email.
- That data is in memory only and resets on refresh, and what would be needed to make it persistent.
- Tech notes: vanilla HTML/CSS/JS, single file, no dependencies.

## 3. Push the code

- Commit any new or changed files. End the commit message with the attribution line given in the conversation's system reminder, if present.
- If `origin` is missing, `git remote add origin <URL>`. If it exists with a different URL, ask before changing it.
- Use `git branch -M main`, then show the user `git status` and the files about to be pushed and ask for confirmation. Then `git push -u origin main`. Never force-push.
- If the push fails on authentication, tell the user to sign in from a normal terminal (`gh auth login`) and stop.

## 4. GitHub Actions CI/CD and Pages

Create `.github/workflows/deploy.yml` that deploys on push to `main` (and `workflow_dispatch`):

- `permissions`: `contents: read`, `pages: write`, `id-token: write`.
- `concurrency` group `pages`, `cancel-in-progress: false`.
- A `build` job that checks out the repo, runs a check step (confirm `index.html` exists and is non-empty, and fail if it still matches a real email pattern in `FORMSUBMIT_ENDPOINT`), copies `index.html` into a `_site/` folder, then uses `actions/configure-pages`, `actions/upload-pages-artifact` (path `_site`).
- A `deploy` job using `actions/deploy-pages` with the `github-pages` environment.
- Pin to current major versions of the official `actions/*` actions. Don't add npm, a build tool or third-party actions.

Enable Pages with the workflow as the source:
`gh api -X POST repos/OWNER/REPO/pages -f build_type=workflow` (if it already exists, use `-X PUT`).

Commit and push the workflow, then watch the run with `gh run watch`. If it fails, read the logs with `gh run view --log-failed`, fix the cause, and push again. When it succeeds, fetch the live URL with `gh api repos/OWNER/REPO/pages --jq .html_url` and open it or fetch it to confirm it loads.

## 4b. Screenshot the live site and add it to the README

Once the Pages URL loads, capture evidence of the deployed site:

- Use the Playwright MCP tools (`browser_navigate`, then `browser_take_screenshot` with full-page enabled) on the live Pages URL, at a 1280px-wide desktop viewport. If the Playwright MCP tools aren't loaded in this session, run Playwright directly (`playwright` from npm, installed in the scratchpad folder, using `channel: "msedge"` or `"chrome"`) and tell the user you did.
- Wait for the page content to render before capturing (e.g. for the first `.card`), and capture a fresh load so no test data appears.
- Save it as `docs/screenshot.png` in the repo.
- Look at the image to check it shows the real content, not an error page or blank screen.
- Embed it in `README.md` under the live-site link, with alt text and a one-line caption: `![Screenshot of the deployed site](docs/screenshot.png)`.
- Commit `docs/screenshot.png` and the README change, push, and let the workflow redeploy.
- The screenshot is public, so check it contains no personal data or real email addresses before committing.

## 5. About section: description, tags, homepage

Use `gh repo edit OWNER/REPO` to set:

- `--description` with a short summary, e.g. "Single-file IT PMO Kanban board demo: drag and drop, filters, FormSubmit notifications. Vanilla HTML/CSS/JS."
- `--homepage` with the GitHub Pages URL from step 4.
- Topics, one `--add-topic` per tag. Add all relevant ones: `kanban`, `kanban-board`, `project-management`, `task-management`, `pmo`, `it-project-management`, `vanilla-javascript`, `javascript`, `html`, `css`, `single-page-app`, `drag-and-drop`, `github-pages`, `github-actions`, `formsubmit`, `no-dependencies`, `demo`. Topics must be lowercase, with only letters, numbers and hyphens, and at most 50 characters each. GitHub allows up to 20 topics.

Then verify with `gh repo view OWNER/REPO --json description,homepageUrl,repositoryTopics`.

## 6. Final report

Give the user: the repo URL, the live Pages URL, the screenshot path (`docs/screenshot.png`), the workflow status, the scan result (what was checked and anything left for them to decide), and anything not done. Say plainly if a step failed or was skipped.
