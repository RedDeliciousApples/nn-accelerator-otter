# Prints the board's serial output until a line says DONE, or time runs out.
param([string]$Port = "COM4", [int]$Seconds = 180)
$s = New-Object System.IO.Ports.SerialPort $Port, 115200, None, 8, One
$s.ReadTimeout = 500
$s.Open()
Write-Output "listening on $Port"
$end = (Get-Date).AddSeconds($Seconds)
while ((Get-Date) -lt $end) {
    try { $line = $s.ReadLine().TrimEnd() } catch [TimeoutException] { continue }
    Write-Output $line
    if ($line -eq "DONE") { break }
}
$s.Close()
