# Reads the radio messages out with a Windows voice and saves them to sounds\voice, one file per message.
# The game then plays them through its own radio effect. Replace any of the files with a recording of your own.
# Run VOICES.bat rather than this. Files that exist already are left alone.
param([string]$Voice = "")
$root = Split-Path -Parent $PSScriptRoot
$out = Join-Path $root "sounds\voice"
New-Item -ItemType Directory -Force -Path $out | Out-Null
Add-Type -AssemblyName System.Speech
$speaker = New-Object System.Speech.Synthesis.SpeechSynthesizer
if ($Voice -ne "") {
    $speaker.SelectVoice($Voice)
} else {
    $english = $speaker.GetInstalledVoices() | Where-Object { $_.Enabled -and $_.VoiceInfo.Culture.TwoLetterISOLanguageName -eq "en" } | Select-Object -First 1
    if ($english) { $speaker.SelectVoice($english.VoiceInfo.Name) }
}
$speaker.Rate = 2
$lines = New-Object System.Collections.Generic.List[string]
foreach ($t in @("Man down", "Mortars on the way", "Smoke out", "Ammunition topped up", "Patched up", "Squad: attacking there", "Squad: defending there",
        "Squad: fighting on our own", "Squad: on you", "Squad: no way to reach that", "Nobody is close enough to help", "Nobody is close enough to throw smoke there",
        "Spawn beacon lost", "The next sector is open", "That's it, we've won", "Fall back, it's over", "Cease fire", "Enemy spotted",
        "West bridge destroyed", "East bridge destroyed", "Far west bridge destroyed", "Far east bridge destroyed",
        "West bridge mended", "East bridge mended", "Far west bridge mended", "Far east bridge mended")) { $lines.Add($t) }
foreach ($n in 1..4) { foreach ($left in @("One", "2", "3")) { $lines.Add("Sector $n taken. $left left") } }
$vehicles = Get-Content (Join-Path $root "data\vehicles.json") -Raw | ConvertFrom-Json
foreach ($v in $vehicles.vehicles) { $lines.Add("Enemy " + $v.name.ToLower() + " spotted") }
$armies = Get-Content (Join-Path $root "data\factions.json") -Raw | ConvertFrom-Json
foreach ($f in $armies.factions) {
    $lines.Add($f.name + " heavy bombers inbound")
    $lines.Add($f.name + " heavy bombers inbound, armour at the base")
}
$maps = @(Get-ChildItem (Join-Path $root "data\maps") -Filter *.json)
$maps += @(Get-ChildItem (Join-Path $root "mods") -Recurse -Filter *.json -ErrorAction SilentlyContinue | Where-Object { $_.Directory.Name -eq "maps" })
foreach ($file in $maps) {
    $map = Get-Content $file.FullName -Raw | ConvertFrom-Json
    foreach ($p in $map.points) {
        $lines.Add("We have taken " + $p.name)
        $lines.Add("We are losing " + $p.name)
        $lines.Add("Squad: attacking " + $p.name)
        $lines.Add("Squad: defending " + $p.name)
    }
}
$made = 0
foreach ($line in ($lines | Select-Object -Unique)) {
    $name = ($line.ToLower() -replace '[^a-z0-9]+', '_').Trim('_')
    $path = Join-Path $out ($name + ".wav")
    if (Test-Path $path) { continue }
    $speaker.SetOutputToWaveFile($path)
    $speaker.Speak($line.Replace("Squad: ", ""))
    $made++
}
$speaker.SetOutputToNull()
$speaker.Dispose()
Write-Host "$made messages made in $out"
