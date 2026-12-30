$ErrorActionPreference = "Stop"

$apiUrl = "https://automatio.ai/api/v1"
$apiKey = $OctopusParameters["Automatio.Task.ApiKey"]
$goal = $OctopusParameters["Automatio.Task.Goal"]
$expectedText = $OctopusParameters["Automatio.Task.ExpectedText"]
$timeoutText = $OctopusParameters["Automatio.Task.TimeoutMinutes"]

if ([string]::IsNullOrWhiteSpace($apiKey)) {
    throw "Required parameter 'API key' (Automatio.Task.ApiKey) is not specified."
}
if ([string]::IsNullOrWhiteSpace($goal)) {
    throw "Required parameter 'Task' (Automatio.Task.Goal) is not specified."
}
$timeoutMinutes = 0
if (-not [int]::TryParse($timeoutText, [ref]$timeoutMinutes) -or $timeoutMinutes -lt 1) {
    throw "Parameter 'Timeout in minutes' (Automatio.Task.TimeoutMinutes) must be a whole number of 1 or more. It is '$timeoutText'."
}

# Windows PowerShell 5.1 does not always offer TLS 1.2 by itself.
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
# The progress bar of Invoke-WebRequest is written to the log and slows Windows PowerShell down.
$ProgressPreference = "SilentlyContinue"

# Sends one request. The answer is read as UTF-8, because Windows PowerShell 5.1 would guess another encoding.
# Limits (429), errors of the server (5xx) and a lost connection are tried again, everything else fails at once.
function Invoke-Automatio {
    param (
        [string]$Method,
        [string]$Path,
        $Body
    )

    $request = @{
        Method          = $Method
        Uri             = "$apiUrl$Path"
        Headers         = @{ Authorization = "Bearer $apiKey" }
        UseBasicParsing = $true
        TimeoutSec      = 60
    }
    if ($null -ne $Body) {
        $request.ContentType = "application/json; charset=utf-8"
        $request.Body = [Text.Encoding]::UTF8.GetBytes(($Body | ConvertTo-Json -Compress))
    }

    $attempts = 5
    for ($attempt = 1; $attempt -le $attempts; $attempt++) {
        try {
            $response = Invoke-WebRequest @request
            return [Text.Encoding]::UTF8.GetString($response.RawContentStream.ToArray()) | ConvertFrom-Json
        }
        catch {
            $statusCode = 0
            if ($null -ne $_.Exception.Response) {
                $statusCode = [int]$_.Exception.Response.StatusCode
            }
            $message = $_.Exception.Message
            $errorBody = ""
            if ($null -ne $_.ErrorDetails) {
                $errorBody = $_.ErrorDetails.Message
            }
            elseif ($_.Exception.Response -is [Net.HttpWebResponse]) {
                # Windows PowerShell 5.1 often leaves ErrorDetails empty, the answer is then still in the stream.
                $stream = $_.Exception.Response.GetResponseStream()
                if ($stream.CanSeek) { $stream.Position = 0 }
                $errorBody = (New-Object IO.StreamReader($stream, [Text.Encoding]::UTF8)).ReadToEnd()
            }
            if (-not [string]::IsNullOrWhiteSpace($errorBody)) {
                try {
                    $details = $errorBody | ConvertFrom-Json
                    if ($details.error) { $message = $details.error }
                }
                catch {
                    Write-Verbose "The error has no JSON body."
                }
            }
            $canRetry = $statusCode -eq 0 -or $statusCode -eq 429 -or $statusCode -ge 500
            if (-not $canRetry -or $attempt -eq $attempts) {
                throw "Automatio answered with an error (HTTP $statusCode): $message"
            }
            $wait = 5 * $attempt
            Write-Verbose "HTTP $statusCode, $message. Next try in $wait seconds."
            Start-Sleep -Seconds $wait
        }
    }
}

# The same idempotencyKey is sent on every try, so a repeated request never starts a second task.
$job = Invoke-Automatio -Method "POST" -Path "/agent" -Body @{
    goal           = $goal
    idempotencyKey = "octopus-$([Guid]::NewGuid())"
}
$jobId = $job.jobId
if ([string]::IsNullOrWhiteSpace($jobId)) {
    throw "Automatio did not return a task ID."
}
Write-Host "Task $jobId is running. Waiting for up to $timeoutMinutes minutes."
Set-OctopusVariable -name "TaskId" -value $jobId

$deadline = (Get-Date).AddMinutes($timeoutMinutes)
$pause = 3
while ($job.status -eq "running") {
    if ((Get-Date) -ge $deadline) {
        throw "Task $jobId is not done after $timeoutMinutes minutes. It goes on in Automatio: https://automatio.ai/chat/$jobId"
    }
    Start-Sleep -Seconds $pause
    $pause = [Math]::Min($pause + 2, 15)
    $job = Invoke-Automatio -Method "GET" -Path "/agent/$jobId"
}

$answer = [string]$job.result
$credits = [string]$job.creditsSpent
Set-OctopusVariable -name "Answer" -value $answer
Set-OctopusVariable -name "CreditsSpent" -value $credits

if ($job.status -ne "completed") {
    if ($answer) { Write-Host $answer }
    if ($job.status -eq "awaiting_input") {
        throw "Task $jobId waits for an answer from you: https://automatio.ai/chat/$jobId"
    }
    throw "Task $jobId ended with the status '$($job.status)'."
}

Write-Host "Task $jobId is done. Credits spent: $credits"
Write-Host $answer

if (-not [string]::IsNullOrWhiteSpace($expectedText)) {
    if ($answer.IndexOf($expectedText, [StringComparison]::OrdinalIgnoreCase) -lt 0) {
        throw "The answer does not contain the expected text '$expectedText'."
    }
    Write-Host "The answer contains the expected text '$expectedText'."
}
