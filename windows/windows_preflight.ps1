# gather host data
param(
    [string]$CloudEndpoint = "ts01-b.cloudsink.net",
    [int]$Port = 443,
    [int]$MinFreeGB = 5,
    [string]$OutputDir = "C:\Temp"
)
$ProgressPreference = 'SilentlyContinue'
$os = Get-CimInstance Win32_OperatingSystem
$cDrive = Get-PSDrive C
$freeGB = [math]::Round($cDrive.Free / 1GB , 2)
$netTest = Test-NetConnection -ComputerName $CloudEndpoint -Port $Port -WarningAction SilentlyContinue
$av = Get-CimInstance -Namespace root\SecurityCenter2 -ClassName AntiVirusProduct

# Build result object
$result = [PSCustomObject]@{
    Timestamp = (Get-Date -Format "yyyy-MM-dd HH:mm:ss")
    ComputerName = $os.CSName
    OS = $os.Caption
    BuildNumber = $os.BuildNumber
    FreeGB = $freeGB
    CloudReachable = $netTest.TcpTestSucceeded
    InstalledAV = ($av.displayName -join '; ')
    ReadyToDeploy = ($freeGB -gt $MinFreeGB -and $netTest.TcpTestSucceeded -eq $true)

}

# print to screen
$result

# make sure C:\Temp exists, then export to CSV

if (-not (Test-Path $OutputDir)) {
    New-Item -Path $OutputDir -ItemType Directory -Force | Out-Null

}

$outFile = "$OutputDir\PreFlight_$($os.CSName).csv"
$result | Export-Csv -Path $outFile -noTypeInformation

if ($result.ReadyToDeploy) {
    Write-Output "PASS: $($result.ComputerName) passed all pre-flight checks."
    exit 0
} else {
    Write-Error "FAIL: $($result.ComputerName) failed pre-flight (FreeGB=$($result.FreeGB), CloudReachable=$($result.CloudReachable))."
    exit 1
}