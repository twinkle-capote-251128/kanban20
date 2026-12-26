<#
  Claude Code PostToolUse hook (see .claude/settings.json).

  The website has a cute IT-assistant chatbot (bottom right). Claude Code hooks cannot watch website
  visitors, so the chatbot and its click-to-speak greeting live in index.html. This hook is the guard
  rail: whenever Claude edits or writes index.html it checks that
    - the chat widget, panel and its text chat are still there,
    - clicking the widget still speaks "Hi, I am your IT assistant. How can I help you?",
    - the code between "// BEGIN IT-ASSISTANT" and "// END IT-ASSISTANT" stays local and safe:
      no network calls, no storage, no innerHTML / eval / document.write (user text is shown with textContent).
  On a problem it exits with code 2 and prints the reasons to stderr, which Claude Code feeds back to Claude.
#>
$ErrorActionPreference = "Stop"
$raw = [Console]::In.ReadToEnd()
try { $event = $raw | ConvertFrom-Json } catch { exit 0 }

$path = $event.tool_input.file_path
if (-not $path -or $path -notmatch '(^|[\\/])index\.html$') { exit 0 }
if (-not (Test-Path $path)) { exit 0 }

$html = Get-Content -Raw -Encoding UTF8 $path
$problems = New-Object System.Collections.Generic.List[string]
function Need($ok, $msg) { if (-not $ok) { $script:problems.Add($msg) } }

Need ($html -match 'id="chatWidget"')                           'The chat widget button (id="chatWidget") is missing.'
Need ($html -match 'id="chatPanel"')                            'The chat panel (id="chatPanel") is missing.'
Need ($html -match 'id="chatInput"' -and $html -match 'id="chatForm"') 'The text chat form/input is missing.'
Need ($html -match 'role="log"')                                'The chat log must keep role="log" (screen readers).'
Need ($html -match 'CHAT_GREETING_SPEECH\s*=\s*"Hi,? I am your IT assistant\.? How can I help you\?"') 'The spoken greeting must read: Hi, I am your IT assistant. How can I help you?'
Need ($html -match 'speechSynthesis' -and $html -match 'SpeechSynthesisUtterance') 'Voice is missing: the greeting must use speechSynthesis.'
Need ($html -match 'chatSpeak\(CHAT_GREETING_SPEECH\)')         'Opening the widget by click must call chatSpeak(CHAT_GREETING_SPEECH).'
Need ($html -match 'initChatbot\(\);')                          'initChatbot() is never called from init().'

$m = [regex]::Match($html, '(?s)// BEGIN IT-ASSISTANT.*?// END IT-ASSISTANT')
if (-not $m.Success) {
  $problems.Add('The "// BEGIN IT-ASSISTANT" ... "// END IT-ASSISTANT" markers are missing, so the chatbot code cannot be verified.')
} else {
  $code = $m.Value
  Need ($code -notmatch 'fetch\s*\(|XMLHttpRequest|WebSocket|sendBeacon|EventSource') 'The chatbot must stay local: no network calls (fetch/XHR/WebSocket/sendBeacon) inside the IT-ASSISTANT block.'
  Need ($code -notmatch 'localStorage|sessionStorage|indexedDB|document\.cookie')     'The chatbot must not use browser storage (see CLAUDE.md).'
  Need ($code -notmatch 'innerHTML|outerHTML|insertAdjacentHTML|document\.write|\beval\s*\(|new Function') 'The chatbot must show text with textContent only: innerHTML/eval/document.write are not allowed in the IT-ASSISTANT block.'
}

if ($problems.Count -gt 0) {
  [Console]::Error.WriteLine("The IT-assistant chatbot in index.html is broken:")
  $problems | ForEach-Object { [Console]::Error.WriteLine(" - " + $_) }
  [Console]::Error.WriteLine("Restore it (see the IT-ASSISTANT block in index.html, and CLAUDE.md).")
  exit 2
}
exit 0
