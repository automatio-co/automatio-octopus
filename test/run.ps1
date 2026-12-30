# Runs the script of the step template against test/stub.mjs, with small stand-ins for what Octopus provides.
$ErrorActionPreference = "Stop"
$template = Get-Content "$PSScriptRoot/../automatio-run-task.json" -Raw -Encoding UTF8 | ConvertFrom-Json
$body = $template.Properties."Octopus.Action.Script.ScriptBody".Replace("https://automatio.ai/api/v1", "http://127.0.0.1:8099/api/v1")
$script = [ScriptBlock]::Create($body)
$failures = 0

function Test-Step {
    param ([string]$Name, [hashtable]$Values, [string]$Fails, [hashtable]$Outputs = @{})
    $global:outputs = @{}
    function global:Set-OctopusVariable { param ($name, $value) $global:outputs[$name] = $value }
    $global:OctopusParameters = @{ "Automatio.Task.ApiKey" = "test-key"; "Automatio.Task.TimeoutMinutes" = "5" }
    foreach ($key in $Values.Keys) { $global:OctopusParameters["Automatio.Task.$key"] = $Values[$key] }
    $problem = ""
    $log = ""
    try { $log = & $script 6>&1 | Out-String } catch { $problem = $_.Exception.Message }
    $ok = if ($Fails) { $problem -like "*$Fails*" } else { $problem -eq "" }
    foreach ($key in $Outputs.Keys) { if ($global:outputs[$key] -ne $Outputs[$key]) { $ok = $false } }
    if (-not $ok) { $script:failures++ }
    Write-Host ("{0}  {1}  [{2}] {3}" -f $(if ($ok) { "PASS" } else { "FAIL" }), $Name, $problem, ($global:outputs | ConvertTo-Json -Compress))
}

$umlaut = "gr" + [char]0xFC + [char]0xDF + "e " + [char]0x20AC
Test-Step "gives the answer and its outputs" @{ Goal = "Say hello" } -Outputs @{ Answer = "Done: Say hello"; CreditsSpent = "21" }
Test-Step "keeps letters outside ASCII" @{ Goal = "Say $umlaut" } -Outputs @{ Answer = "Done: Say $umlaut" }
Test-Step "accepts an expected text in other case" @{ Goal = "Say hello"; ExpectedText = "SAY HELLO" }
Test-Step "fails without the expected text" @{ Goal = "Say hello"; ExpectedText = "goodbye" } -Fails "does not contain the expected text 'goodbye'"
Test-Step "tries again after an error of the server" @{ Goal = "FLAKY start" } -Outputs @{ Answer = "Done: FLAKY start" }
Test-Step "fails when the task failed" @{ Goal = "FAIL now" } -Fails "ended with the status 'failed'"
Test-Step "names a task that waits for an answer" @{ Goal = "ASK me" } -Fails "waits for an answer from you"
Test-Step "shows the message of a refused key" @{ Goal = "Say hello"; ApiKey = "wrong" } -Fails "(HTTP 401): Invalid API key"
Test-Step "needs a key" @{ Goal = "Say hello"; ApiKey = " " } -Fails "Required parameter 'API key'"
Test-Step "needs a task" @{ Goal = "" } -Fails "Required parameter 'Task'"
Test-Step "needs a whole number of minutes" @{ Goal = "Say hello"; TimeoutMinutes = "soon" } -Fails "must be a whole number"
Test-Step "stops waiting at the timeout" @{ Goal = "SLOW work"; TimeoutMinutes = "1" } -Fails "is not done after 1 minutes"

$log = Invoke-RestMethod "http://127.0.0.1:8099/log"
$flaky = @($log.jobs | Where-Object { $_.goal -eq "FLAKY start" })
if ($flaky.Count -ne 1) { $failures++; Write-Host "FAIL  a repeated request started $($flaky.Count) tasks" } else { Write-Host "PASS  a repeated request starts one task" }
Write-Host "PowerShell $($PSVersionTable.PSVersion): $failures failed"
exit $failures
