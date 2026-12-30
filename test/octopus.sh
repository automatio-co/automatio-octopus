#!/usr/bin/env bash
# Starts a real Octopus Server, imports the step template and runs it on the server's own worker.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
random() { openssl rand -hex 24 | tr 'a-f' 'A-F'; }
SA_PASSWORD="Aa1!$(random)"; ADMIN_PASSWORD="Aa1!$(random)"; API_KEY="API-$(random | cut -c1-32)"
docker network create octo
docker run -d --name sql --network octo -e ACCEPT_EULA=Y -e MSSQL_PID=Express -e "MSSQL_SA_PASSWORD=$SA_PASSWORD" mcr.microsoft.com/mssql/server:2022-latest
docker run -d --name stub --network octo -v "$root/test:/t:ro" node:22-alpine node /t/stub.mjs
sleep 25
docker run -d --name octopus --network octo -p 8080:8080 --privileged \
  -e ACCEPT_EULA=Y -e DISABLE_DIND=Y -e ADMIN_USERNAME=admin -e "ADMIN_PASSWORD=$ADMIN_PASSWORD" -e ADMIN_EMAIL=admin@example.com \
  -e "ADMIN_API_KEY=$API_KEY" -e "MASTER_KEY=$(openssl rand -base64 16)" \
  -e "DB_CONNECTION_STRING=Server=sql,1433;Database=OctopusDeploy;User Id=sa;Password=$SA_PASSWORD;TrustServerCertificate=true" \
  octopusdeploy/octopusdeploy:latest
api() { curl -sS --fail-with-body -H "X-Octopus-ApiKey: $API_KEY" -H 'content-type: application/json' "$@"; }
for i in $(seq 1 90); do api http://localhost:8080/api/users/me >/dev/null 2>&1 && break; sleep 5; done
echo "Octopus Server $(api http://localhost:8080/api | jq -r .Version)"
docker exec octopus sh -c 'command -v pwsh' || { echo "installing PowerShell in the container"
  docker exec -u root octopus sh -c 'set -e; cd /tmp; (command -v curl >/dev/null || (apt-get update -qq && apt-get install -y -qq curl)) >/dev/null; curl -sSL -o p.tgz https://github.com/PowerShell/PowerShell/releases/download/v7.4.6/powershell-7.4.6-linux-x64.tar.gz; mkdir -p /opt/pwsh; tar xzf p.tgz -C /opt/pwsh; chmod +x /opt/pwsh/pwsh; ln -sf /opt/pwsh/pwsh /usr/bin/pwsh; pwsh --version'; }
space=$(api http://localhost:8080/api/spaces/all | jq -r '.[0].Id')
# Only the address of the API is changed for the test.
sed 's#https://automatio.ai/api/v1#http://stub:8099/api/v1#' "$root/automatio-run-task.json" | jq 'del(.Id)' > /tmp/template.json
template=$(api -X POST "http://localhost:8080/api/$space/actiontemplates" -d @/tmp/template.json | jq -r .Id)
echo "imported as $template"
run() { # goal, expected text, wanted state
  local body task state
  body=$(jq -n --arg t "$template" --arg s "$space" --arg g "$1" --arg e "$2" '{Name:"AdHocScript",Description:"Run step template",SpaceId:$s,
    Arguments:{MachineIds:[],TenantIds:[],TargetRoles:[],EnvironmentIds:[],WorkerIds:[],WorkerPoolIds:[],TargetType:"OctopusServer",ActionTemplateId:$t,
    Properties:{"Automatio.Task.ApiKey":{HasValue:true,NewValue:"test-key"},"Automatio.Task.Goal":$g,"Automatio.Task.ExpectedText":$e,"Automatio.Task.TimeoutMinutes":"5"}}}')
  task=$(api -X POST "http://localhost:8080/api/$space/tasks" -d "$body" | jq -r .Id)
  for i in $(seq 1 60); do state=$(api "http://localhost:8080/api/tasks/$task" | jq -r .State); case $state in Success|Failed|Canceled|TimedOut) break;; esac; sleep 3; done
  echo "--- $1 -> $state (wanted $3)"; api "http://localhost:8080/api/tasks/$task/raw"
  [ "$state" = "$3" ]
}
run "Say hello from Octopus" "hello" Success
run "Say hello from Octopus" "goodbye" Failed
run "FAIL now" "" Failed
echo "all runs in the real Octopus Server ended as wanted"
