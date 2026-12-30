# Automatio step template for Octopus Deploy

Gives a task in plain words to the AI agent [Automatio](https://automatio.ai), waits until it is done and writes the answer to the deployment log. The step can fail the deployment when the answer does not contain a text that you expect.

An example for the step after a deployment: *Open https://example.com, check that the page shows version #{Octopus.Release.Number}, and answer PASS or FAIL.*, with the expected text `PASS`.

## Use it

1. In Octopus open **Deploy > Step Templates** (or **Library > Step templates**) and press **Import**.
2. Paste the content of [`automatio-run-task.json`](automatio-run-task.json).
3. Add the step **Automatio - Run a Task** to a process or a runbook.

| Parameter | What it is |
| --- | --- |
| API key | From [your API keys](https://automatio.ai/integrations?tab=api-keys), with **Agent runs** ticked |
| Task | What to do, in plain words. Octopus variables work. |
| Expected text | Optional. The step fails when the answer does not contain it. |
| Timeout in minutes | How long to wait, 30 at first |

Output variables for later steps: `Answer`, `TaskId`, `CreditsSpent`.

It needs Windows PowerShell 5.1 or PowerShell 7 on the worker, and an Automatio account. A new account starts with 1,000 free credits, no card needed.

## Work on it

`src/run-task.ps1` is the script, `python3 build.py` puts it into the JSON file. The tests run the script on Windows PowerShell 5.1 and PowerShell 7 against a stand-in for the API, run the checks of the Octopus library, and import and run the template in a real Octopus Server.

MIT License. Automatio, support@automatio.ai
