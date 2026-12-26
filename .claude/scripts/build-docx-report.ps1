<#
  Builds a Word (.docx) report from a JSON file. No Word, Python or npm needed.

  Usage:
    powershell -NoProfile -ExecutionPolicy Bypass -File .claude/scripts/build-docx-report.ps1 -InputJson report.json -OutDocx security/report.docx

  JSON: { "blocks": [ ... ] } where each block is one of:
    { "type": "title",   "text": "..." }
    { "type": "h1",      "text": "..." }
    { "type": "h2",      "text": "..." }
    { "type": "p",       "text": "..." }                    (add "bold": true for bold)
    { "type": "bullet",  "text": "..." }
    { "type": "table",   "widths": [2000, 1200, 6000], "rows": [["Header A","Header B"], ["a","b"]] }
                         (first row is the header; widths are in twentieths of a point, sum about 9000)
    { "type": "pagebreak" }
#>
param(
  [Parameter(Mandatory = $true)][string]$InputJson,
  [Parameter(Mandatory = $true)][string]$OutDocx
)
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem

function Esc([string]$s) { if ($null -eq $s) { return "" }; [Security.SecurityElement]::Escape($s) }
function Run([string]$text, [bool]$bold = $false, [string]$color = "") {
  $rpr = ""
  if ($bold) { $rpr += "<w:b/>" }
  if ($color) { $rpr += '<w:color w:val="' + $color + '"/>' }
  if ($rpr) { $rpr = "<w:rPr>$rpr</w:rPr>" }
  '<w:r>' + $rpr + '<w:t xml:space="preserve">' + (Esc $text) + '</w:t></w:r>'
}
function Para([string]$text, [string]$style = "", [bool]$bold = $false, [string]$numId = "") {
  $ppr = ""
  if ($style) { $ppr += '<w:pStyle w:val="' + $style + '"/>' }
  if ($numId) { $ppr += '<w:numPr><w:ilvl w:val="0"/><w:numId w:val="' + $numId + '"/></w:numPr>' }
  if ($ppr) { $ppr = "<w:pPr>$ppr</w:pPr>" }
  "<w:p>$ppr" + (Run $text $bold) + "</w:p>"
}
function SeverityColor([string]$t) {
  switch -Regex ($t) { '^Critical$' { return "C00000" } '^High$' { return "E36C09" } '^Medium$' { return "B58900" } '^Low$' { return "2E75B6" } '^(Info|Informational)$' { return "595959" } default { return "" } }
}
function Table($b) {
  $widths = @($b.widths); $rows = @($b.rows)
  $x = '<w:tbl><w:tblPr><w:tblStyle w:val="TableGrid"/><w:tblW w:w="' + (($widths | Measure-Object -Sum).Sum) + '" w:type="dxa"/><w:tblLayout w:type="fixed"/></w:tblPr><w:tblGrid>'
  foreach ($w in $widths) { $x += '<w:gridCol w:w="' + $w + '"/>' }
  $x += "</w:tblGrid>"
  for ($r = 0; $r -lt $rows.Count; $r++) {
    $x += "<w:tr>"; if ($r -eq 0) { $x = $x -replace '<w:tr>$', '<w:tr><w:trPr><w:tblHeader/></w:trPr>' }
    $cells = @($rows[$r])
    for ($c = 0; $c -lt $widths.Count; $c++) {
      $t = if ($c -lt $cells.Count) { [string]$cells[$c] } else { "" }
      $tcpr = '<w:tcW w:w="' + $widths[$c] + '" w:type="dxa"/>'
      if ($r -eq 0) { $tcpr += '<w:shd w:val="clear" w:color="auto" w:fill="1F3864"/>' }
      $color = ""; $bold = $false
      if ($r -eq 0) { $color = "FFFFFF"; $bold = $true } else { $sc = SeverityColor $t; if ($sc) { $color = $sc; $bold = $true } }
      $x += '<w:tc><w:tcPr>' + $tcpr + '</w:tcPr><w:p><w:pPr><w:spacing w:before="40" w:after="40"/></w:pPr>' + (Run $t $bold $color) + '</w:p></w:tc>'
    }
    $x += "</w:tr>"
  }
  $x + "</w:tbl><w:p/>"
}

$spec = Get-Content -Raw -Encoding UTF8 $InputJson | ConvertFrom-Json
$body = ""
foreach ($b in $spec.blocks) {
  switch ($b.type) {
    "title"     { $body += Para $b.text "Title" }
    "h1"        { $body += Para $b.text "Heading1" }
    "h2"        { $body += Para $b.text "Heading2" }
    "p"         { $body += Para $b.text "" ([bool]$b.bold) }
    "bullet"    { $body += Para $b.text "" $false "1" }
    "table"     { $body += Table $b }
    "pagebreak" { $body += '<w:p><w:r><w:br w:type="page"/></w:r></w:p>' }
    default     { throw "Unknown block type: $($b.type)" }
  }
}

$ns = 'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"'
$document = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:document ' + $ns + '><w:body>' + $body +
  '<w:sectPr><w:pgSz w:w="12240" w:h="15840"/><w:pgMar w:top="1440" w:right="1440" w:bottom="1440" w:left="1440" w:header="720" w:footer="720" w:gutter="0"/></w:sectPr></w:body></w:document>'

$styles = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:styles ' + $ns + '>' +
  '<w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:ascii="Arial" w:hAnsi="Arial" w:cs="Arial"/><w:sz w:val="21"/></w:rPr></w:rPrDefault><w:pPrDefault><w:pPr><w:spacing w:after="120" w:line="276" w:lineRule="auto"/></w:pPr></w:pPrDefault></w:docDefaults>' +
  '<w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/></w:style>' +
  '<w:style w:type="paragraph" w:styleId="Title"><w:name w:val="Title"/><w:basedOn w:val="Normal"/><w:pPr><w:spacing w:before="0" w:after="200"/></w:pPr><w:rPr><w:b/><w:color w:val="1F3864"/><w:sz w:val="48"/></w:rPr></w:style>' +
  '<w:style w:type="paragraph" w:styleId="Heading1"><w:name w:val="heading 1"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/><w:pPr><w:keepNext/><w:spacing w:before="320" w:after="120"/><w:outlineLvl w:val="0"/></w:pPr><w:rPr><w:b/><w:color w:val="1F3864"/><w:sz w:val="32"/></w:rPr></w:style>' +
  '<w:style w:type="paragraph" w:styleId="Heading2"><w:name w:val="heading 2"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/><w:pPr><w:keepNext/><w:spacing w:before="240" w:after="80"/><w:outlineLvl w:val="1"/></w:pPr><w:rPr><w:b/><w:color w:val="2E75B6"/><w:sz w:val="26"/></w:rPr></w:style>' +
  '<w:style w:type="table" w:styleId="TableGrid"><w:name w:val="Table Grid"/><w:tblPr><w:tblBorders><w:top w:val="single" w:sz="4" w:color="A6A6A6"/><w:left w:val="single" w:sz="4" w:color="A6A6A6"/><w:bottom w:val="single" w:sz="4" w:color="A6A6A6"/><w:right w:val="single" w:sz="4" w:color="A6A6A6"/><w:insideH w:val="single" w:sz="4" w:color="A6A6A6"/><w:insideV w:val="single" w:sz="4" w:color="A6A6A6"/></w:tblBorders><w:tblCellMar><w:left w:w="100" w:type="dxa"/><w:right w:w="100" w:type="dxa"/></w:tblCellMar></w:tblPr></w:style>' +
  '</w:styles>'

$numbering = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:numbering ' + $ns + '><w:abstractNum w:abstractNumId="0"><w:multiLevelType w:val="hybridMultilevel"/><w:lvl w:ilvl="0"><w:start w:val="1"/><w:numFmt w:val="bullet"/><w:lvlText w:val="&#8226;"/><w:lvlJc w:val="left"/><w:pPr><w:ind w:left="720" w:hanging="360"/></w:pPr></w:lvl></w:abstractNum><w:num w:numId="1"><w:abstractNumId w:val="0"/></w:num></w:numbering>'

$contentTypes = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/><Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/><Override PartName="/word/numbering.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.numbering+xml"/></Types>'
$rootRels = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>'
$docRels = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/><Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/numbering" Target="numbering.xml"/></Relationships>'

$outPath = [IO.Path]::GetFullPath($OutDocx)
$dir = Split-Path $outPath
if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force $dir | Out-Null }
if (Test-Path $outPath) { Remove-Item $outPath -Force }
$zip = [IO.Compression.ZipFile]::Open($outPath, 'Create')
function AddPart($name, $text) {
  $e = $zip.CreateEntry($name); $w = New-Object IO.StreamWriter($e.Open(), (New-Object Text.UTF8Encoding($false))); $w.Write($text); $w.Close()
}
AddPart "[Content_Types].xml" $contentTypes
AddPart "_rels/.rels" $rootRels
AddPart "word/document.xml" $document
AddPart "word/styles.xml" $styles
AddPart "word/numbering.xml" $numbering
AddPart "word/_rels/document.xml.rels" $docRels
$zip.Dispose()

# Verify: every XML part must parse.
$chk = [IO.Compression.ZipFile]::OpenRead($outPath)
foreach ($e in $chk.Entries) { $r = New-Object IO.StreamReader($e.Open()); [xml]$null = $r.ReadToEnd(); $r.Close() }
$chk.Dispose()
Write-Output "OK: wrote $outPath ($((Get-Item $outPath).Length) bytes)"
