# gather host data
$ProgressPreference = 'SilentlyContinue'
$os = Get-CimInstance Win32_OperatingSystem
$cDrive = Get-PSDrive C
$freeGB = [math]::Round($cDrive.Free / 1GB , 2)
$netTest = Test-NetConnection -ComputerName ts01-b.cloudsink.net -Port 443 -WarningAction SilentlyContinue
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
    ReadyToDeploy = ($freeGB -gt 5 -and $netTest.TcpTestSucceeded -eq $true)

}

# print to screen
$result

# make sure C:\Temp exists, then export to CSV
$outDir = "C:\Temp"
if (-not (Test-Path $outDir)) {
    New-Item -Path $outDir -ItemType Directory -Force | Out-Null

}

$outFile = "$outDir\PreFlight_$($os.CSName).csv"
$result | Export-Csv -Path $outFile -noTypeInformation