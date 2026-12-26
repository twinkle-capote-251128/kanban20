<#
  Claude Code PostToolUse hook (see .claude/settings.json).

  The website shows a cute "IT meeting" dialog after the visitor has been on the page for 10 seconds.
  Claude Code hooks cannot watch website visitors, so the behaviour itself lives in index.html
  (initMeetingReminder). This hook is the guard rail: whenever Claude edits or writes index.html, it
  checks that the reminder is still intact. If a required piece is missing it exits with code 2 and
  prints the problem to stderr, which Claude Code feeds back to Claude so it can fix the edit.

  Input: the hook JSON on stdin (tool_input.file_path). Output: nothing on success (exit 0).
#>
$ErrorActionPreference = "Stop"
$raw = [Console]::In.ReadToEnd()
try { $event = $raw | ConvertFrom-Json } catch { exit 0 }   # not our concern if the input is not JSON

$path = $event.tool_input.file_path
if (-not $path -or $path -notmatch '(^|[\\/])index\.html$') { exit 0 }   # only guard index.html
if (-not (Test-Path $path)) { exit 0 }

$html = Get-Content -Raw -Encoding UTF8 $path
$problems = New-Object System.Collections.Generic.List[string]

function Need($ok, $msg) { if (-not $ok) { $script:problems.Add($msg) } }

Need ($html -match 'id="meetingDialog"')                       'The <dialog id="meetingDialog"> element is missing.'
Need ($html -match 'function initMeetingReminder')             'initMeetingReminder() is missing.'
Need ($html -match 'initMeetingReminder\(\);')                 'initMeetingReminder() is never called from init().'
Need ($html -match 'const MEETING_NOTICE\s*=')                 'The MEETING_NOTICE config constant is missing.'
Need ($html -match 'delaySeconds\s*:\s*10\b')                  'MEETING_NOTICE.delaySeconds must stay 10 (the dialog opens after 10 seconds).'
Need ($html -match 'room\s*:\s*"888"')                         'MEETING_NOTICE.room must be "888".'
Need ($html -match 'weekday\s*:\s*3\b')                        'MEETING_NOTICE.weekday must be 3 (Wednesday).'
Need ($html -match '(?i)attendance is mandatory')              'The text "Attendance is mandatory" is missing from the dialog.'
Need ($html -match 'id="meetOk"')                              'The dialog needs its "Got it!" close button (id="meetOk").'
Need ($html -notmatch 'localStorage|sessionStorage|document\.cookie') 'Storage APIs are not allowed in this project (see CLAUDE.md).'

if ($problems.Count -gt 0) {
  [Console]::Error.WriteLine("The IT-meeting reminder in index.html is broken:")
  $problems | ForEach-Object { [Console]::Error.WriteLine(" - " + $_) }
  [Console]::Error.WriteLine("Restore it (see MEETING_NOTICE and initMeetingReminder in index.html, and CLAUDE.md).")
  exit 2
}
exit 0
