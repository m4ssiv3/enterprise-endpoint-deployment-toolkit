param(
    [Parameter(Mandatory = $true)]
    [string]$ManagerIP,
    [string]$AgentVersion = "4.14.12",
    [string]$AgentGroup = "default",
    [string]$LogDir = "C:\Temp"
)

$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

# Idempotency check: skip if WazuhSvc is already installed and running

$svc = Get-Service -Name WazuhSvc -ErrorAction SilentlyContinue
if ($svc -and $svc.Status -eq 'Running') {
    Write-Output "SKIP: WazuhSvc is already installed and running $env:COMPUTERNAME."
    exit 0
}

# Ensure log directory exists
if (-not (Test-Path $LogDir)) {
    New-Item -Path $LogDir -ItemType Directory -Force | Out-Null
}

# Download matching Wazuh Agent MSI

$msiUrl  = "https://packages.wazuh.com/4.x/windows/wazuh-agent-$AgentVersion-1.msi"
$msiPath = "$env:TEMP\wazuh-agent-$AgentVersion.msi"
$logFile = "$LogDir\wazuh_install_$env:COMPUTERNAME.log"

Write-Output "Downloading Wazuh Agent $AgentVersion from $msiUrl ..."
Invoke-WebRequest -Uri $msiUrl -OutFile $msiPath

# Silent MSI install with verbose log and exit code capture
$msiArgs = @(
    "/i", "`"$msiPath`""
    "/q"
    "WAZUH_MANAGER=$ManagerIP"
    "WAZUH_AGENT_GROUP=$AgentGroup"
    "/L*v", "`"$logFile`""
)
Write-Output "Installing Wazuh Agent Pointing to manager $ManagerIP..."
$proc = Start-Process -FilePath "msiexec.exe" -ArgumentList $msiArgs -Wait -PassThru

if ($proc.ExitCode -notin @(0, 3010)) {
    Write-Error "FAIL: msiexec exited with code $($proc.ExitCode). Check log: $logFile"
    exit $proc.ExitCode
}

# Start the service and verify it is running

Start-Service -Name WazuhSvc
Start-Sleep -Seconds 3
$verify = Get-Service -Name WazuhSvc -ErrorAction SilentlyContinue

if ($verify -and $verify.Status -eq 'running') {
    Write-Output "PASS: Wazuh Agent $AgentVersion installed and WazuhSvc is Running on $env:COMPUTERNAME."
    exit 0
} else {
    Write-Error "FAIL: WazuhSvc did not reach Running state. Check $logFile"
    exit 1
}