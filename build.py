"""Puts src/run-task.ps1 into the step template JSON that Octopus Deploy imports."""
import json, pathlib

root = pathlib.Path(__file__).parent
def par(id_, name, label, help_, default, control):
    return {"Id": id_, "Name": f"Automatio.Task.{name}", "Label": label, "HelpText": help_, "DefaultValue": default,
            "DisplaySettings": {"Octopus.ControlType": control}}

template = {
    "Id": "5b0c1f6e-3d0a-4c55-9a86-7f2f0d9be4c1",
    "Name": "Automatio - Run a Task",
    "Description": "Gives a task in plain words to the AI agent [Automatio](https://automatio.ai), waits until it is done and writes the answer to the log. "
                   "The agent opens web pages in a real browser, does research, and writes and runs code.\n\n"
                   "Examples: \"Open https://example.com, check that the page shows version #{Octopus.Release.Number}, and answer PASS or FAIL\", "
                   "or \"Read the release notes at https://example.com/changelog and sum them up in three sentences\".\n\n"
                   "The step can fail the deployment when the answer does not contain a text that you expect.\n\n"
                   "Output variables for the steps after it: `Answer`, `TaskId` and `CreditsSpent`, for example "
                   "`#{Octopus.Action[Automatio - Run a Task].Output.Answer}`.\n\n"
                   "Needs an Automatio account with credits, and a worker or target with Windows PowerShell 5.1 or PowerShell 7 that can reach `automatio.ai` over HTTPS.",
    "ActionType": "Octopus.Script",
    "Version": 1,
    "CommunityActionTemplateId": None,
    "Packages": [],
    "GitDependencies": [],
    "Properties": {
        "Octopus.Action.Script.ScriptSource": "Inline",
        "Octopus.Action.Script.Syntax": "PowerShell",
        "Octopus.Action.Script.ScriptBody": (root / "src/run-task.ps1").read_text(),
    },
    "Parameters": [
        par("0f5a3c0e-6a35-4a0c-9f0f-1f6f2a3f7a01", "ApiKey", "API key",
            "An Automatio API key. Create one at https://automatio.ai/integrations?tab=api-keys and tick **Agent runs**.", "", "Sensitive"),
        par("0f5a3c0e-6a35-4a0c-9f0f-1f6f2a3f7a02", "Goal", "Task",
            "What the agent should do, in plain words. Say what the answer should look like. Octopus variables such as `#{Octopus.Release.Number}` can be used.", "", "MultiLineText"),
        par("0f5a3c0e-6a35-4a0c-9f0f-1f6f2a3f7a03", "ExpectedText", "Expected text",
            "Optional. The step fails when the answer does not contain this text. Upper and lower case do not matter.", "", "SingleLineText"),
        par("0f5a3c0e-6a35-4a0c-9f0f-1f6f2a3f7a04", "TimeoutMinutes", "Timeout in minutes",
            "How long to wait for the answer. The step fails after this time, the task itself goes on in Automatio.", "30", "SingleLineText"),
    ],
    "StepPackageId": "Octopus.Script",
    "$Meta": {"ExportedAt": "2026-12-30T10:00:00.000Z", "OctopusVersion": "2027.0.13669", "Type": "ActionTemplate"},
    "LastModifiedBy": "automatio-co",
    "Category": "automatio",
}
(root / "automatio-run-task.json").write_text(json.dumps(template, indent=2, ensure_ascii=False) + "\n")
