# Rubika upload relay for Amir Original. Run on an always-on computer in Iran (Windows 10/11).
# Put a GitHub token (fine-grained, this repo only, Contents: read and write) in github-token.txt next to this file.
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$dir = Split-Path -Parent $MyInvocation.MyCommand.Path
$tok = (Get-Content (Join-Path $dir 'github-token.txt') -Raw).Trim()
$repo = 'abbasepic/amir-original-media'
$H = @{ Authorization = "Bearer $tok"; 'User-Agent' = 'rubika-relay'; Accept = 'application/vnd.github+json' }
$api = "https://api.github.com/repos/$repo/contents"
$done = ''
function Log($m) { $l = "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') $m"; Write-Host $l; Add-Content (Join-Path $dir 'relay-log.txt') $l -Encoding UTF8 }
function Put-Result($id, $body) {
  $sha = $null; try { $sha = (Invoke-RestMethod -Headers $H -Uri "$api/outbox/result.json?ref=main").sha } catch {}
  $json = (@{ id = $id; body = $body } | ConvertTo-Json -Compress)
  $b = @{ message = "relay result $id"; branch = 'main'; content = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($json)) }
  if ($sha) { $b.sha = $sha }
  Invoke-RestMethod -Method Put -Headers $H -Uri "$api/outbox/result.json" -Body ($b | ConvertTo-Json) -ContentType 'application/json' | Out-Null
}
Log 'relay started - keep this window open'
try { Invoke-RestMethod -Headers $H -Uri "https://api.github.com/repos/$repo" | Out-Null; Log 'GitHub OK' } catch { Log "GitHub NOT reachable: $($_.Exception.Message)" }
try { $r = Invoke-WebRequest -Uri 'https://messengerg2f1.rubika.ir/' -UseBasicParsing -TimeoutSec 15; Log 'Rubika upload server OK' } catch { if ($_.Exception.Response) { Log 'Rubika upload server OK' } else { Log "Rubika upload server NOT reachable: $($_.Exception.Message)" } }
while ($true) {
  try {
    $f = Invoke-RestMethod -Headers $H -Uri "$api/outbox/job.json?ref=main"
    $job = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($f.content)) | ConvertFrom-Json
    $age = ((Get-Date).ToUniversalTime() - ([datetimeoffset]::Parse($job.created)).UtcDateTime).TotalMinutes
    if ($job.id -and $job.id -ne $done -and $age -lt 15) {
      Log "new job $($job.id)"
      $img = Join-Path $env:TEMP 'rubika-post.jpg'
      Invoke-WebRequest -Headers @{ Authorization = "Bearer $tok"; 'User-Agent' = 'rubika-relay'; Accept = 'application/vnd.github.raw' } -Uri "$api/outbox/post.jpg?ref=main" -OutFile $img -UseBasicParsing
      $out = & curl.exe -s --max-time 120 -F "file=@$img;type=image/jpeg" $job.url
      Log "upload answer: $out"
      Put-Result $job.id "$out"
      $done = $job.id
    }
  } catch { Log "error: $($_.Exception.Message)" }
  Start-Sleep -Seconds 20
}
