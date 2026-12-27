#
# Copyright (C) 2025-26 https://github.com/ArKT-7/Auto-Installer-Forge
#
# Made For Processing ROMs containing payload.bin, converts them into a ready-to-flash super.img, and generates a fully automated installation package for Fastboot or Recovery, which can later be flashed using my custom flasher scripts.

param (
    [string]$InputPath = "",
    [string]$ConfigPath = ""
)

$ErrorActionPreference = 'Continue'
try {
    [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
    [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor [System.Net.SecurityProtocolType]::Tls12
} catch {}

# Set up directories
$BaseUrl = "https://raw.githubusercontent.com/adrnsyhmstfa/Auto-Installer-Forge/main"
$OriginalDir = (Get-Location).Path
$ScriptRoot = $PSScriptRoot
if ([string]::IsNullOrEmpty($ScriptRoot)) { $ScriptRoot = $OriginalDir }
$IsRepoCheckout = Test-Path (Join-Path $ScriptRoot "auto-installer-scripts")

$driveLetter = if ((Get-Location).Drive) { (Get-Location).Drive.Name + ":" } else { "C:" }
$driveInfo = Get-PSDrive -Name $driveLetter.TrimEnd(':')
if ($IsRepoCheckout) {
    $autoinstallerDir = $ScriptRoot
    $outDir = Join-Path $ScriptRoot "out"
    $binsDir = Join-Path ([System.IO.Path]::GetTempPath()) "Auto-Installer-Forge_bins"
} else {
    $autoinstallerDir = Join-Path $driveLetter "Auto-Installer-Forge"
    $binsDir = Join-Path $autoinstallerDir "bin"
    $outDir = Join-Path $autoinstallerDir "out"
}
$busyboxPath = Join-Path $binsDir "busybox.exe"
$otaripperPath = Join-Path $binsDir "otaripper.exe"
$sevenZipPath = Join-Path $binsDir "7zzs.exe"
$simg2imgPath = Join-Path $binsDir "simg2img.exe"
$lpmake = Join-Path $binsDir "lpmake.exe"
$lpunpack = Join-Path $binsDir "lpunpack.exe"
$magiskbootPath = Join-Path $binsDir "magiskboot.exe"
$figletPath = Join-Path $binsDir "figlet.exe"
$checksumFile = Join-Path $binsDir "checksum.arkt"

$script:Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$script:ChecksumMap = @{}
$script:ChecksumAvailable = $true

function print {
    param (
        [string]$Message,
        [ConsoleColor]$Color = "White"
    )
    Write-Host "$Message" -ForegroundColor $Color
}

function log {
    param (
        [string]$Message,
        [ConsoleColor]$Color = "White"
    )
    $timestamp = Get-Date -Format "HH:mm:ss"
    Write-Host "[$timestamp] $Message" -ForegroundColor $Color
}

function lognl {
    param (
        [string]$Message,
        [ConsoleColor]$Color = "White"
    )
    $timestamp = Get-Date -Format "HH:mm:ss"
    Write-Host "`n[$timestamp] $Message" -ForegroundColor $Color
}

function Prompt {
    param (
        [string]$Message,
        [ConsoleColor]$Color = "White"
    )
    Write-Host $Message -ForegroundColor $Color -NoNewline
    return Read-Host
}

function nl {
    param (
        [int]$n = 1
    )
    for ($i = 0; $i -lt $n; $i++) {
        Write-Host ""
    }
}

function Write-Utf8NoBom {
    param (
        [string]$Path,
        [string]$Content
    )
    [System.IO.File]::WriteAllText($Path, $Content, $script:Utf8NoBom)
}

function Write-Utf8LinesNoBom {
    param (
        [string]$Path,
        [string[]]$Lines,
        [string]$NewLine = "`n",
        [bool]$TrailingNewLine = $true
    )
    $txt = ($Lines -join $NewLine) + $(if ($TrailingNewLine) { $NewLine } else { "" })
    [System.IO.File]::WriteAllText($Path, $txt, $script:Utf8NoBom)
}

foreach ($dir in @($autoinstallerDir, $binsDir)) {
    if (-not (Test-Path $dir -PathType Container)) {
        print "`n`nCreating directory: $dir" DarkCyan
        try {
            $null = New-Item -Path $dir -ItemType Directory -Force -ErrorAction SilentlyContinue
        } catch {
            print "`n`nError creating directory: $dir`n$($_.Exception.Message)" Red
        }
    }
}

$requiredtools = [ordered]@{
    "busybox.exe" = "$BaseUrl/bin/windows_amd64/busybox.exe"
    "otaripper.exe" = "$BaseUrl/bin/windows_amd64/otaripper.exe"
    "simg2img.exe" = "$BaseUrl/bin/windows_amd64/simg2img.exe"
    "7zzs.exe" = "$BaseUrl/bin/windows_amd64/7zzs.exe"
    "magiskboot.exe" = "$BaseUrl/bin/windows_amd64/magiskboot.exe"
    "lpunpack.exe" = "$BaseUrl/bin/windows_amd64/lpunpack.exe"
    "lpmake.exe" = "$BaseUrl/bin/windows_amd64/lpmake.exe"
    "cygwin1.dll" = "$BaseUrl/bin/windows_amd64/cygwin1.dll"
    "figlet.exe" = "$BaseUrl/bin/windows_amd64/figlet.exe"
    "standard.flf" = "$BaseUrl/bin/figlet_fonts/standard.flf"
    "nancyj.flf" = "$BaseUrl/bin/figlet_fonts/nancyj.flf"
    "sblood.flf" = "$BaseUrl/bin/figlet_fonts/sblood.flf"
    "checksum.arkt" = "$BaseUrl/bin/checksum.arkt"
}

function Show-Progress {
    param (
        [Parameter(Mandatory)]
        [Single]$TotalValue,
        [Parameter(Mandatory)]
        [Single]$CurrentValue,
        [Parameter(Mandatory)]
        [string]$ProgressText,
        [Parameter()]
        [string]$ValueSuffix,
        [Parameter()]
        [int]$BarSize = 40,
        [Parameter()]
        [switch]$Complete
    )
    $percent = $CurrentValue / $TotalValue
    $percentComplete = $percent * 100
    if ($ValueSuffix) {
        $ValueSuffix = " $ValueSuffix"
    }
    if ($psISE) {
        Write-Progress "$ProgressText $CurrentValue$ValueSuffix of $TotalValue$ValueSuffix" -id 0 -percentComplete $percentComplete            
    }
    else {
        $curBarSize = $BarSize * $percent
        $progbar = ""
        $progbar = $progbar.PadRight($curBarSize,[char]9608)
        $progbar = $progbar.PadRight($BarSize,[char]9617)
        
        if (!$Complete.IsPresent) {
            Write-Host -NoNewLine "`r$ProgressText $progbar [ $($CurrentValue.ToString("#.###").PadLeft($TotalValue.ToString("#.###").Length))$ValueSuffix ] $($percentComplete.ToString("##0.00").PadLeft(6)) %"
        }
        else {
            Write-Host -NoNewLine "`r$ProgressText $progbar [ $($TotalValue.ToString("#.###").PadLeft($TotalValue.ToString("#.###").Length))$ValueSuffix ] $($percentComplete.ToString("##0.00").PadLeft(6)) %"                    
        }                
    }   
}

# to load checksums
function Load-Checksums {
    param (
        [string]$Path
    )
    $script:ChecksumMap = @{}
    if (-not (Test-Path $Path)) {
        $script:ChecksumAvailable = $false
        return
    }
    foreach ($line in (Get-Content -Path $Path -ErrorAction SilentlyContinue)) {
        if ($line -match '^([^=]+)=([0-9a-fA-F]{64})$') {
            $script:ChecksumMap[$matches[1].Trim()] = $matches[2].Trim().ToLower()
        }
    }
    if ($script:ChecksumMap.Count -eq 0) {
        $script:ChecksumAvailable = $false
    }
}

# to verify checksum
function Verify-Checksum {
    param (
        [string]$FilePath,
        [string]$ExpectedChecksum
    )
    if (-not $script:ChecksumAvailable) {
        return $true
    }
    if ([string]::IsNullOrEmpty($ExpectedChecksum)) {
        print "[WARNING] No checksum found for $(Split-Path -Leaf $FilePath), skipping verification." Yellow
        return $true
    }
    if (-not (Test-Path $FilePath)) {
        print "[ERROR] File $(Split-Path -Leaf $FilePath) does not exist for checksum verification!" Red
        return $false
    }
    $actual = (Get-FileHash -Path $FilePath -Algorithm SHA256).Hash.ToLower()
    if ($actual -eq $ExpectedChecksum.ToLower()) {
        print " $(Split-Path -Leaf $FilePath) checksum matched!`n" Green
        return $true
    } else {
        print "`n[ERROR] Checksum mismatch for $(Split-Path -Leaf $FilePath)! Expected: $ExpectedChecksum, Got: $actual" Red
        return $false
    }
}

# to download a single file
function Download-SingleFile {
    param (
        [string]$Url,
        [string]$DestinationPath,
        [string]$DisplayName,
        [switch]$Quiet
    )
    $parent = Split-Path -Path $DestinationPath -Parent
    if (-not (Test-Path $parent)) {
        $null = New-Item -Path $parent -ItemType Directory -Force
    }

    # Copy local file if running inside repo locally
    if ($IsRepoCheckout -and $Url.StartsWith("$BaseUrl/")) {
        $relPath = $Url.Substring($BaseUrl.Length + 1).TrimStart('/') -replace '/', '\'
        $localSrc = Join-Path $ScriptRoot $relPath
        if (Test-Path $localSrc -PathType Leaf) {
            Copy-Item -Path $localSrc -Destination $DestinationPath -Force
            print "[LOCAL] $DisplayName ready." DarkCyan
            return $true
        }
    }

    if (-not $Quiet) {
        Write-Host "`n"
        log "[INFO] Downloading $DisplayName..." DarkCyan
    }
    try {
        $storeEAP = $ErrorActionPreference
        $ErrorActionPreference = 'Stop'
        $response = Invoke-WebRequest -Uri $Url -Method Head -UseBasicParsing
        [long]$fileSizeBytes = 0
        if ($response.Headers['Content-Length']) {
            [long]$fileSizeBytes = [long]$response.Headers['Content-Length']
        }
        $fileSizeMB = [Math]::Max(0.01, ($fileSizeBytes / 1MB))

        $request = [System.Net.HttpWebRequest]::Create($Url)
        $request.AllowAutoRedirect = $true
        $webResponse = $request.GetResponse()
        if ($fileSizeBytes -le 0 -and $webResponse.ContentLength -gt 0) {
            $fileSizeBytes = $webResponse.ContentLength
            $fileSizeMB = $fileSizeBytes / 1MB
        }
        $responseStream = $webResponse.GetResponseStream()
        $fileStream = New-Object System.IO.FileStream($DestinationPath, [System.IO.FileMode]::Create)
        $buffer = New-Object byte[] 65536
        [long]$totalBytesRead = 0
        do {
            $bytesRead = $responseStream.Read($buffer, 0, $buffer.Length)
            if ($bytesRead -gt 0) {
                $fileStream.Write($buffer, 0, $bytesRead)
                $totalBytesRead += $bytesRead
                if ($fileSizeBytes -gt 0) {
                    Show-Progress -TotalValue $fileSizeMB -CurrentValue ($totalBytesRead / 1MB) -ProgressText "Downloading $DisplayName" -ValueSuffix "MB"
                }
            }
        } while ($bytesRead -gt 0)
        if ($fileSizeBytes -gt 0) {
            Show-Progress -TotalValue $fileSizeMB -CurrentValue ($totalBytesRead / 1MB) -ProgressText "Downloading $DisplayName" -ValueSuffix "MB" -Complete
        }
        $fileStream.Close()
        $responseStream.Close()
        $webResponse.Close()
        $ErrorActionPreference = $storeEAP
        # print "[SUCCESS] $DisplayName downloaded." Green
        return $true
    }
    catch {
        $ErrorActionPreference = $storeEAP
        log "[ERROR] Download breaks with error : $($_.Exception.Message)" Red
        return $false
    }
}

# attempt download with checksum validation
function Download-WithFallback {
    param (
        [string]$PrimaryUrl,
        [string]$FallbackUrl,
        [string]$DestFile,
        [string]$FileKey
    )
    $disp = Split-Path -Leaf $DestFile

    # Copy local file from primary or fallback url if running inside repo locally
    if ($IsRepoCheckout) {
        foreach ($urlCand in @($PrimaryUrl, $FallbackUrl)) {
            if ($urlCand.StartsWith("$BaseUrl/")) {
                $relPath = $urlCand.Substring($BaseUrl.Length + 1).TrimStart('/') -replace '/', '\'
                $localSrc = Join-Path $ScriptRoot $relPath
                if (Test-Path $localSrc -PathType Leaf) {
                    $parent = Split-Path -Path $DestFile -Parent
                    if (-not (Test-Path $parent)) {
                        $null = New-Item -Path $parent -ItemType Directory -Force
                    }
                    Copy-Item -Path $localSrc -Destination $DestFile -Force
                    print "[LOCAL] Copied $disp from repo." DarkCyan
                    return $true
                }
            }
        }
    }

    $expectedChecksum = $script:ChecksumMap[$FileKey]
    if (Download-SingleFile -Url $PrimaryUrl -DestinationPath $DestFile -DisplayName $disp -Quiet) {
        if (Verify-Checksum -FilePath $DestFile -ExpectedChecksum $expectedChecksum) {
            return $true
        } else {
            print "[WARNING] Checksum mismatch, trying fallback...`n" Yellow
            Remove-Item -Path $DestFile -Force -ErrorAction SilentlyContinue
        }
    } else {
        print "[WARNING] Primary download failed, trying fallback...`n" Yellow
    }

    # try downloading from fallback source
    if (Download-SingleFile -Url $FallbackUrl -DestinationPath $DestFile -DisplayName $disp -Quiet) {
        if (Verify-Checksum -FilePath $DestFile -ExpectedChecksum $expectedChecksum) {
            return $true
        } else {
            print "[ERROR] Fallback checksum mismatch! Continuing with warning...`n" Red
            return $false
        }
    } else {
        print "[ERROR] Failed to download $disp from both sources! Continuing..." Red
        return $false
    }
}

# Merge OrangeFox R12.9 (taoyao) into vendor_boot.img using in-place magiskboot cpio
function Patch-TwrpRecovery {
    param (
        [string]$ConfArg,
        [string]$TargetFolder,
        [string]$ImagesDir
    )
    $installTwrp = ""
    if (-not [string]::IsNullOrEmpty($ConfArg) -and (Test-Path $ConfArg)) {
        $m = Select-String -Path $ConfArg -Pattern '^INSTALL_ORANGEFOX=([01])' | Select-Object -Last 1
        if (-not $m) { $m = Select-String -Path $ConfArg -Pattern '^INSTALL_TWRP=([01])' | Select-Object -Last 1 }
        if ($m) { $installTwrp = $m.Matches[0].Groups[1].Value }
    }

    if ([string]::IsNullOrEmpty($installTwrp)) {
        print "`nDo you want to integrate OrangeFox Recovery R12.9 (taoyao) into vendor_boot.img?"
        print "1) Yes"
        print "2) No"
        do {
            $choice = Prompt "Enter selection (1-2): "
            if ($choice -eq "1") { $installTwrp = "1"; break }
            if ($choice -eq "2") { $installTwrp = "0"; break }
            print "Invalid option." Red
        } while ($true)
    }

    if ($installTwrp -ne "1") { return }

    $ofoxUrl = if ($env:RECOVERY_ZIP_URL) { $env:RECOVERY_ZIP_URL } else { "https://sourceforge.net/projects/ammarbahtiarasli/files/recovery/OrangeFox/OrangeFox-R12.9_A16-Stable-20261203-taoyao.zip/download" }
    $ofoxZip = Join-Path $binsDir "orangefox_taoyao.zip"
    $vbootImg = Join-Path $ImagesDir "vendor_boot.img"
    $workRoot = Join-Path $binsDir "ofox_patch_work"
    $workVendor = Join-Path $workRoot "vendor"
    $workExt = Join-Path $workRoot "ext"
    [long]$maxVbootSize = 100663296L # 96 MB (BOARD_VENDOR_BOOTIMAGE_PARTITION_SIZE for taoyao)

    if (-not (Test-Path $vbootImg)) {
        log "[WARNING] vendor_boot.img not found, skipping OrangeFox integration..." Yellow
        return
    }
    if (-not (Test-Path $magiskbootPath)) {
        log "[WARNING] magiskboot.exe not found at $magiskbootPath, skipping OrangeFox integration..." Yellow
        return
    }

    log "[INFO] Downloading OrangeFox Recovery (taoyao)..." DarkCyan
    $dlOk = $false
    for ($attempt = 1; $attempt -le 3; $attempt++) {
        try {
            Invoke-WebRequest -Uri $ofoxUrl -OutFile $ofoxZip -UseBasicParsing
            if ((Test-Path $ofoxZip) -and (Get-Item $ofoxZip).Length -gt 0) {
                $dlOk = $true
                break
            }
        } catch {
            log "[WARNING] Download attempt $attempt/3 failed: $($_.Exception.Message)" Yellow
            Start-Sleep -Seconds 3
        }
    }
    if (-not $dlOk) {
        log "[WARNING] Failed to download OrangeFox zip, skipping recovery integration..." Yellow
        Remove-Item $ofoxZip -Force -ErrorAction SilentlyContinue
        return
    }

    if (Test-Path $workRoot) { Remove-Item $workRoot -Recurse -Force -ErrorAction SilentlyContinue }
    $null = New-Item -Path $workVendor, $workExt -ItemType Directory -Force

    log "[INFO] Extracting fox_vendor_ramdisk.cpio.gz..." DarkCyan
    & $sevenZipPath e $ofoxZip "fox_vendor_ramdisk.cpio.gz" "-o$workRoot" -y > $null
    $foxGz = Join-Path $workRoot "fox_vendor_ramdisk.cpio.gz"
    $foxCpio = Join-Path $workRoot "fox_ramdisk.cpio"
    if (-not (Test-Path $foxGz) -or (Get-Item $foxGz).Length -eq 0) {
        log "[WARNING] fox_vendor_ramdisk.cpio.gz not found in recovery zip, skipping..." Yellow
        Remove-Item $workRoot, $ofoxZip -Recurse -Force -ErrorAction SilentlyContinue
        return
    }

    log "[INFO] Decompressing OrangeFox vendor ramdisk..." DarkCyan
    & $magiskbootPath decompress $foxGz $foxCpio *> (Join-Path $workRoot "decompress.log")
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path $foxCpio) -or (Get-Item $foxCpio).Length -eq 0) {
        log "[WARNING] Failed to decompress fox_vendor_ramdisk.cpio.gz, skipping..." Yellow
        Remove-Item $workRoot, $ofoxZip -Recurse -Force -ErrorAction SilentlyContinue
        return
    }

    log "[INFO] Unpacking ROM vendor_boot.img..." DarkCyan
    Push-Location $workVendor
    & $magiskbootPath unpack -h $vbootImg *> (Join-Path $workRoot "unpack.log")
    $vendorRamdisk = Join-Path $workVendor "ramdisk.cpio"
    $vendorDtb = Join-Path $workVendor "dtb"
    $unpackRc = $LASTEXITCODE
    Pop-Location
    if ($unpackRc -ne 0 -or -not (Test-Path $vendorRamdisk) -or -not (Test-Path $vendorDtb)) {
        log "[WARNING] Failed to unpack vendor_boot.img (missing ramdisk.cpio or dtb), skipping..." Yellow
        Remove-Item $workRoot, $ofoxZip -Recurse -Force -ErrorAction SilentlyContinue
        return
    }

    & $magiskbootPath cpio $vendorRamdisk "exists system/bin/recovery" *> $null
    $hasSysRec = ($LASTEXITCODE -eq 0)
    & $magiskbootPath cpio $vendorRamdisk "exists sbin/recovery" *> $null
    $hasSbinRec = ($LASTEXITCODE -eq 0)
    if (-not $hasSysRec -and -not $hasSbinRec) {
        log "[WARNING] ROM vendor_boot does not contain recovery binary (not A15+ vendor_boot-as-recovery). Leaving vendor_boot untouched." Yellow
        Remove-Item $workRoot, $ofoxZip -Recurse -Force -ErrorAction SilentlyContinue
        return
    }

    log "[INFO] Merging ROM first_stage_ramdisk, fstab.*, and kernel modules in-place via magiskboot cpio..." DarkCyan
    $lsOut = & $magiskbootPath cpio $vendorRamdisk "ls -r" 2> (Join-Path $workRoot "ls.log")
    if ($LASTEXITCODE -ne 0) {
        log "[WARNING] Failed to list ROM vendor_boot ramdisk entries, keeping original..." Yellow
        Remove-Item $workRoot, $ofoxZip -Recurse -Force -ErrorAction SilentlyContinue
        return
    }

    $dirsSet = New-Object 'System.Collections.Generic.HashSet[string]'
    $extCmds = New-Object 'System.Collections.Generic.List[string]'
    $addCmds = New-Object 'System.Collections.Generic.List[string]'
    $idx = 0

    foreach ($line in $lsOut) {
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        $parts = $line -split "`t"
        if ($parts.Count -lt 6) { continue }
        $perm = $parts[0]
        $entry = $parts[5].Trim()
        if ([string]::IsNullOrEmpty($entry)) { continue }
        $match = ($entry -eq "first_stage_ramdisk" -or $entry.StartsWith("first_stage_ramdisk/") -or
                  $entry -eq "lib/modules" -or $entry.StartsWith("lib/modules/") -or
                  $entry -eq "vendor/lib/modules" -or $entry.StartsWith("vendor/lib/modules/") -or
                  $entry.StartsWith("fstab."))
        if (-not $match) { continue }
        $ftype = $perm.Substring(0, 1)
        if ($ftype -eq "l") {
            log "[WARNING] Skipping symlink entry in vendor_boot merge: $entry" Yellow
            continue
        }
        if ($entry.Contains(" ")) { continue }
        $dirWalk = ""
        if ($ftype -eq "d") {
            $dirWalk = $entry
        } elseif ($ftype -eq "-") {
            $slash = $entry.LastIndexOf("/")
            if ($slash -gt 0) { $dirWalk = $entry.Substring(0, $slash) }
        } else {
            continue
        }
        while (-not [string]::IsNullOrEmpty($dirWalk)) {
            [void]$dirsSet.Add($dirWalk)
            $sl = $dirWalk.LastIndexOf("/")
            if ($sl -gt 0) { $dirWalk = $dirWalk.Substring(0, $sl) } else { $dirWalk = "" }
        }
        if ($ftype -eq "-") {
            $idx++
            $tmpF = "item_$idx"
            $mode = if ($perm.Contains("x")) { "0755" } else { "0644" }
            $extCmds.Add("extract $entry $tmpF")
            $addCmds.Add("add $mode $entry $tmpF")
        }
    }

    $dirCmds = New-Object 'System.Collections.Generic.List[string]'
    foreach ($d in ($dirsSet | Sort-Object { $_.Length }, { $_ })) {
        $dirCmds.Add("mkdir 0755 $d")
    }

    $runBatch = {
        param([string]$Target, [System.Collections.Generic.List[string]]$Cmds, [string]$LogFile)
        for ($i = 0; $i -lt $Cmds.Count; $i += 40) {
            $end = [Math]::Min($i + 39, $Cmds.Count - 1)
            $slice = $Cmds.GetRange($i, $end - $i + 1).ToArray()
            & $magiskbootPath cpio $Target @slice *>> $LogFile
            if ($LASTEXITCODE -ne 0) { return $false }
        }
        return $true
    }

    Push-Location $workExt
    $extOk = ($extCmds.Count -eq 0) -or (& $runBatch $vendorRamdisk $extCmds (Join-Path $workRoot "ext.log"))
    Pop-Location
    if (-not $extOk) {
        log "[WARNING] Failed extracting ROM vendor_boot extras, keeping original..." Yellow
        Remove-Item $workRoot, $ofoxZip -Recurse -Force -ErrorAction SilentlyContinue
        return
    }
    $dirsOk = ($dirCmds.Count -eq 0) -or (& $runBatch $foxCpio $dirCmds (Join-Path $workRoot "merge.log"))
    Push-Location $workExt
    $addsOk = ($addCmds.Count -eq 0) -or (& $runBatch $foxCpio $addCmds (Join-Path $workRoot "merge.log"))
    Pop-Location
    if (-not $dirsOk -or -not $addsOk) {
        log "[WARNING] Failed injecting ROM extras into OrangeFox ramdisk, keeping original..." Yellow
        Remove-Item $workRoot, $ofoxZip -Recurse -Force -ErrorAction SilentlyContinue
        return
    }

    Copy-Item -Path $foxCpio -Destination $vendorRamdisk -Force
    $newVboot = Join-Path $workVendor "new-vendor_boot.img"
    Push-Location $workVendor
    & $magiskbootPath repack $vbootImg $newVboot *> (Join-Path $workRoot "repack.log")
    $rcRepack = $LASTEXITCODE
    Pop-Location

    if ($rcRepack -ne 0 -or -not (Test-Path $newVboot) -or (Get-Item $newVboot).Length -eq 0) {
        log "[WARNING] Failed to repack vendor_boot.img with OrangeFox, keeping original..." Yellow
        Remove-Item $workRoot, $ofoxZip -Recurse -Force -ErrorAction SilentlyContinue
        return
    }

    $newSize = (Get-Item $newVboot).Length
    if ($newSize -gt $maxVbootSize) {
        log "[ERROR] Repacked vendor_boot.img ($newSize bytes) exceeds taoyao partition size ($maxVbootSize bytes)! Keeping original." Red
        Remove-Item $workRoot, $ofoxZip -Recurse -Force -ErrorAction SilentlyContinue
        return
    }

    Move-Item -Path $newVboot -Destination $vbootImg -Force
    log "[SUCCESS] OrangeFox R12.9 integrated into vendor_boot.img ($newSize / $maxVbootSize bytes). boot.img untouched." Green
    Remove-Item $workRoot, $ofoxZip -Recurse -Force -ErrorAction SilentlyContinue
}

# to detect both payload.bin and Fastboot ROM
function Get-RomZipPath {
    param (
        [string]$PathArg
    )
    $inputPath = $PathArg
    if ([string]::IsNullOrWhiteSpace($inputPath)) {
        print "`n`n`nPlease enter the full path to an AOSP/FASTBOOT/PORT ROM ZIP file or a folder containing multiple ROM ZIPs:`n" Yellow
        $inputPath = Read-Host "Path"
        nl
    }
    $inputPath = $inputPath.Trim('"').Trim()
    if ([string]::IsNullOrWhiteSpace($inputPath)) {
        lognl "[INFO] No input provided. Exiting...`n" DarkCyan
        exit 1
    }

    function Check-ZipType {
        param (
            [string]$ZipFile
        )
        $zipContent = (& $sevenZipPath l $ZipFile 2>$null) -join "`n"
        if ($zipContent -match "payload\.bin") {
            return "payload"
        }
        elseif ($zipContent -match "super\.(img|zst|img\.zst)") {
            return "fastboot"
        }
        else {
            # print "`n[DEBUG] Unkonwn ROM type for: $(Split-Path -Leaf $ZipFile)" Yellow
            # print "ZIP CONTENTS`n" DarkGray
            # Write-Host $zipContent
            return "unknown"
        }
    }

    $candidateZips = @()
    if (Test-Path $inputPath -PathType Container) {
        lognl "[INFO] Searching for valid ROM ZIP files in the specified folder..." DarkCyan
        $zips = Get-ChildItem -Path $inputPath -Filter *.zip -Recurse

        foreach ($zip in $zips) {
            $type = Check-ZipType $zip.FullName
            if ($type -ne "unknown") {
                $candidateZips += [PSCustomObject]@{ Path = $zip.FullName; Type = $type }
            }
        }
    }
    elseif (Test-Path $inputPath -PathType Leaf) {
        if (-not $inputPath.ToLower().EndsWith(".zip")) {
            lognl "[ERROR] The specified file is not a .zip file. Please provide a valid ZIP archive." Red
            return $null
        }
        $type = Check-ZipType $inputPath
        if ($type -ne "unknown") {
            $candidateZips += [PSCustomObject]@{ Path = (Resolve-Path $inputPath).Path; Type = $type }
        }
    }
    else {
        lognl "[ERROR] The specified path is invalid. Please try again." Red
        return $null
    }

    if ($candidateZips.Count -eq 0) {
        lognl "[ERROR] No valid ROM files (payload.bin or super.img) found." Red
        return $null
    }
    elseif ($candidateZips.Count -eq 1) {
        log "[SUCCESS] Found $($candidateZips[0].Type) ROM: $(Split-Path -Leaf $candidateZips[0].Path)" Green
        return $candidateZips[0]
    }
    else {
        print "`n[INFO] Multiple ROM files found:`n" DarkCyan
        for ($i = 0; $i -lt $candidateZips.Count; $i++) {
            $displayIndex = $i + 1
            print "$displayIndex) [$($candidateZips[$i].Type)] $(Split-Path -Leaf $candidateZips[$i].Path)"
        }
        do {
            nl
            $selection = Prompt "Please enter the number corresponding to the ZIP file to use (1 - $($candidateZips.Count)): " Yellow
            if ($selection -match '^\d+$') {
                $index = [int]$selection - 1
                if ($index -ge 0 -and $index -lt $candidateZips.Count) {
                    return $candidateZips[$index]
                }
            }
            print "[ERROR] Invalid selection. Please enter a valid number between 1 and $($candidateZips.Count)." Red
        } while ($true)
    }
}

function Update-Field {
    param (
        [string]$ConfFile,
        [string]$Field,
        [string]$Label,
        [string]$DirectValue = ""
    )
    $lines = @(Get-Content -Path $ConfFile -Encoding UTF8)
    $lineIndex = $null
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -match "^$Field=") {
            $lineIndex = $i
            break
        }
    }
    if ($null -eq $lineIndex) {
        print "Field $Field not found in $ConfFile"
        return
    }
    $line = $lines[$lineIndex]
    if ($line -match "^$Field=`"([^`"]*)`"") {
        $value = $matches[1]
    } else {
        $value = ""
    }

    if (-not [string]::IsNullOrEmpty($DirectValue)) {
        $newValue = $DirectValue
    } else {
        print "Current ${Label}: $value"
        $newValue = Prompt "Enter new ${Label} (leave blank to keep current): "
        if ([string]::IsNullOrEmpty($newValue)) {
            $newValue = $value
        }
    }
    $lines[$lineIndex] = [regex]::Replace($lines[$lineIndex], "^$Field=`"[^`"]*`"", { param($m) "$Field=`"$newValue`"" })
    Write-Utf8LinesNoBom -Path $ConfFile -Lines $lines
    print "${Label} updated to: $newValue`n"
}

function Update-HashPairs {
    param (
        [string]$ConfFile,
        [string]$ImagesDir
    )
    $lines = @(Get-Content -Path $ConfFile -Encoding UTF8)
    $startIdx = $null
    $endIdx = $null
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -match '^\s*HASH_PAIRS=\(\s*$') {
            $startIdx = $i
        }
        elseif ($null -ne $startIdx -and $lines[$i] -match '^\s*\)\s*$') {
            $endIdx = $i
            break
        }
    }
    if ($null -eq $startIdx -or $null -eq $endIdx) {
        Write-Host "HASH_PAIRS block not found in $ConfFile"
        return
    }
    $before = $lines[0..$startIdx]
    $after = $lines[$endIdx..($lines.Count - 1)]
    $newHashLines = @()
    Get-ChildItem -Path $ImagesDir -Filter *.img | Where-Object { $_.Name -ne "super.img" } | Sort-Object Name | ForEach-Object {
        $hash = (Get-FileHash $_.FullName -Algorithm SHA1).Hash.ToLower()
        $newHashLines += "  `"images/$($_.Name)`" `"$hash`""
    }
    $final = $before + $newHashLines + $after
    Write-Utf8LinesNoBom -Path $ConfFile -Lines $final
    #print "HASH_PAIRS updated in $ConfFile"
}

function Rename-InstallerScripts {
    param (
        [string]$ConfFile,
        [string]$TargetDir,
        [string]$RootString
    )
    $confText = [regex]::Replace((Get-Content -Path $ConfFile -Raw -Encoding UTF8), '(?m)^(\s*)"[^"]*"(\s+"boot"\s+"dtbo")', { param($m) $m.Groups[1].Value + '"' + $RootString + '"' + $m.Groups[2].Value })
    $confText = [regex]::Replace($confText, '(?m)^ROOT_TYPE=.*', { param($m) "ROOT_TYPE=$rootType" })
    Write-Utf8NoBom -Path $ConfFile -Content ($confText -replace "`r`n", "`n")

    $maintainer = ""
    if ($confText -match '(?m)^ROM_MAINTAINER="([^"]*)"') { $maintainer = $matches[1] }
    $romName = "ROM"
    if ($confText -match '(?m)^ROM_NAME="([^"]*)"') { $romName = $matches[1] }
    $sanitized = ($romName -replace ' ', '_') -replace '[^a-zA-Z0-9_-]', ''
    if ([string]::IsNullOrEmpty($sanitized)) { $sanitized = "ROM" }

    $basesLinux = @("install_forge_linux.sh", "update_forge_linux.sh")
    $basesWindows = @("install_forge_windows.bat", "update_forge_windows.bat")

    # update root method & maintainer safely (no $ backreference interpretation)
    foreach ($b in $basesLinux) {
        $p = Join-Path $TargetDir $b
        if (Test-Path $p) {
            $t = Get-Content -Path $p -Raw -Encoding UTF8
            $t = [regex]::Replace($t, '(?m)^root=".*"', { param($m) "root=`"$RootString`"" })
            $t = [regex]::Replace($t, '(?m)^ROM_MAINTAINER=".*"', { param($m) "ROM_MAINTAINER=`"$maintainer`"" })
            Write-Utf8NoBom -Path $p -Content ($t -replace "`r`n", "`n")
        }
    }
    foreach ($b in $basesWindows) {
        $p = Join-Path $TargetDir $b
        if (Test-Path $p) {
            $t = Get-Content -Path $p -Raw -Encoding UTF8
            $t = [regex]::Replace($t, '(?m)^set "root=.*"', { param($m) "set `"root=$RootString`"" })
            $t = [regex]::Replace($t, '(?m)^set "ROM_MAINTAINER=.*"', { param($m) "set `"ROM_MAINTAINER=$maintainer`"" })
            Write-Utf8NoBom -Path $p -Content $t
        }
    }

    # make ASCII and replace in autoinstaller.conf
    $stdFlf = Join-Path $binsDir "standard.flf"
    $fontChoice = if ($romName.ToLower().Contains("derp")) { Join-Path $binsDir "sblood.flf" } else { Join-Path $binsDir "nancyj.flf" }

    $confAsciiLines = (& $figletPath -f $stdFlf -w 100 $romName) | ForEach-Object {
        '"' + (($_ -replace '\\', '\\') -replace '"', '\"') + '"'
    }
    $confLines = @(Get-Content -Path $ConfFile -Encoding UTF8)
    $sIdx = $null; $eIdx = $null
    for ($i = 0; $i -lt $confLines.Count; $i++) {
        if ($confLines[$i] -match '^ASCII_ART_LINES=\(') { $sIdx = $i }
        elseif ($null -ne $sIdx -and $confLines[$i] -match '^\)\s*$') { $eIdx = $i; break }
    }
    if ($null -ne $sIdx -and $null -ne $eIdx) {
        Write-Utf8LinesNoBom -Path $ConfFile -Lines ($confLines[0..$sIdx] + $confAsciiLines + $confLines[$eIdx..($confLines.Count - 1)])
    }

    $bannerRaw = @((& $figletPath -f $fontChoice -w 100 $romName) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    $shBlock = @("    echo") + ($bannerRaw | ForEach-Object {
        $esc = $_ -replace "'", "'\''"
        "    printf ' %s\n' '$esc'"
    })
    $shLogBlock = @("    echo") + ($bannerRaw | ForEach-Object {
        $esc = $_ -replace "'", "'\''"
        "    printf ' %s\n' '$esc' | tee -a `"`$log_file`""
    })
    $batBlock = @("echo.") + ($bannerRaw | ForEach-Object {
        $esc = $_ -replace '\^', '^^' -replace '%', '%%' -replace '&', '^&' -replace '\|', '^|' -replace '<', '^<' -replace '>', '^>' -replace '\)', '^)'
        "echo $esc"
    })
    $batLogBlock = @("echo.") + ($bannerRaw | ForEach-Object {
        $esc = ($_ -replace '%', '%%') -replace '"', ''
        "call :log  `" $esc`""
    })

    $replaceBetween = {
        param([string[]]$Lines, [string]$BeginMarker, [string]$EndMarker, [string[]]$ReplacementLines)
        $res = New-Object System.Collections.Generic.List[string]
        $inside = $false
        foreach ($ln in $Lines) {
            if ($ln -eq $BeginMarker) {
                $res.Add($ln)
                foreach ($rl in $ReplacementLines) { $res.Add($rl) }
                $inside = $true
                continue
            }
            if ($inside) {
                if ($ln -eq $EndMarker) {
                    $res.Add($ln)
                    $inside = $false
                }
                continue
            }
            $res.Add($ln)
        }
        return ,$res.ToArray()
    }

    foreach ($b in $basesLinux) {
        $p = Join-Path $TargetDir $b
        if (-not (Test-Path $p)) { continue }
        $hasTrailing = ([System.IO.File]::ReadAllText($p)).EndsWith("`n")
        $lines = @(Get-Content -Path $p -Encoding UTF8)
        $lines = & $replaceBetween $lines '# BEGIN_ASCII' '# END_ASCII' $shBlock
        $lines = & $replaceBetween $lines '# BEGIN_LOG_ASCII' '# END_LOG_ASCII' $shLogBlock
        Write-Utf8LinesNoBom -Path $p -Lines $lines -NewLine "`n" -TrailingNewLine $hasTrailing
    }
    foreach ($b in $basesWindows) {
        $p = Join-Path $TargetDir $b
        if (-not (Test-Path $p)) { continue }
        $hasTrailing = ([System.IO.File]::ReadAllText($p)).EndsWith("`n")
        $lines = @(Get-Content -Path $p -Encoding UTF8)
        $lines = & $replaceBetween $lines 'REM BEGIN_ASCII' 'REM END_ASCII' $batBlock
        $lines = & $replaceBetween $lines 'REM BEGIN_LOG_ASCII' 'REM END_LOG_ASCII' $batLogBlock
        Write-Utf8LinesNoBom -Path $p -Lines $lines -NewLine "`r`n" -TrailingNewLine $hasTrailing
    }

    # Rename auto-insatller scripts file with new rom name
    $scriptFiles = $basesLinux + $basesWindows
    foreach ($file in $scriptFiles) {
        $src = Join-Path $TargetDir $file
        if (Test-Path $src) {
            $newName = $file -replace 'forge', $sanitized
            Rename-Item -Path $src -NewName $newName -Force
            #print "Renamed: $file -> $newName"
        }
    }
    # Convert .sh and .bat files using busybox dos2unix
    Get-ChildItem -Path (Join-Path $TargetDir "*") -Include *.sh, *.bat -File | ForEach-Object {
        if ($_.Extension -ieq ".sh") {
            & "$busyboxPath" dos2unix $_.FullName
        }
        elseif ($_.Extension -ieq ".bat") {
            & "$busyboxPath" dos2unix -d $_.FullName
        }
    }
    Get-ChildItem -Path (Join-Path $TargetDir "META-INF") -Recurse -File -Include *.sh, *.conf, *.prop, update-binary, update-binary-installer, aroma-config, updater-script | ForEach-Object {
        & "$busyboxPath" dos2unix $_.FullName
    }
}

print "`nAutomating ROM conversion for easy Fastboot/Recovery flashing for Xiaomi 12 Lite 5G (taoyao)`n"
print "This script is Written and Made By ArKT, Telegram - '@ArKT_7', Github - 'ArKT-7'`n"

$minRequiredBytes = 15 * 1GB
if ($driveInfo.Free -lt $minRequiredBytes) {
    log "[WARNING] Low disk space in $outDir! (Available: $([math]::Round($driveInfo.Free / 1MB)) MB)" Yellow
    log "[ERROR] No writable partition with >15GB free space found on drive $driveLetter! Available: $([math]::Round($driveInfo.Free / 1GB, 1)) GB" Red
    exit 1
}

# download required binareis
foreach ($tool in $requiredtools.Keys) {
    $dst = Join-Path $binsDir $tool
    if ($tool -eq "checksum.arkt") {
        $ok = Download-SingleFile -Url $requiredtools[$tool] -DestinationPath $dst -DisplayName $tool -Quiet
        if (-not $ok -or -not (Select-String -Path $dst -Pattern '=' -Quiet -ErrorAction SilentlyContinue)) {
            $script:ChecksumAvailable = $false
        }
    } else {
        if (-not (Download-SingleFile -Url $requiredtools[$tool] -DestinationPath $dst -DisplayName $tool)) {
            exit 1
        }
    }
}
Load-Checksums -Path $checksumFile

if (Test-Path $outDir) {
    # Check if the directory contains any files or only empty folders
    $existing = Get-ChildItem -Path $outDir -Recurse -File -ErrorAction SilentlyContinue
    if ($existing) {
        do {
            print "`n`n`n[WARNING] Existing files found in $outDir. Choose an option:`n" Yellow
            print "1) Delete all existing files from $outDir and start fresh"
            print "2) Move old files to a backup folder"
            print "3) Exit script`n"
            $action = Prompt "Enter your choice (1/2/3): " Yellow

            if ($action -eq "1") {
                log "[INFO] Deleting existing files..." DarkCyan
                Remove-Item -Path "$outDir\*" -Recurse -Force
                print "[SUCCESS] Old files deleted." Green
                break
            }
            elseif ($action -eq "2") {
                $timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
                $folderName = Split-Path -Path $outDir -Leaf
                $backupFolderName = "BACKUP_${timestamp}_$folderName"
                $parentDir = Split-Path -Path $outDir -Parent
                $backupFullPath = Join-Path $parentDir $backupFolderName
                log "[INFO] Moving old files to $backupFullPath..." DarkCyan
                $null = New-Item -Path $backupFullPath -ItemType Directory -Force
                Move-Item -Path "$outDir\*" -Destination $backupFullPath -Force
                print "[SUCCESS] Files moved to $backupFullPath." Green
                break
            }
            elseif ($action -eq "3") {
                log "[INFO] Exiting script. No changes made." DarkCyan
                exit 0
            }
            else {
                log "[ERROR] Invalid input. Please select a valid option (1/2/3)." Red
            }
        } while ($true)
    } else {
        Remove-Item -Path $outDir -Recurse -Force -ErrorAction SilentlyContinue
        $null = New-Item -Path $outDir -ItemType Directory -Force
    }
} else {
    $null = New-Item -Path $outDir -ItemType Directory -Force
}

$romSelection = Get-RomZipPath -PathArg $InputPath
if ($romSelection) {
    $selectedZip = $romSelection.Path
    $romType = $romSelection.Type
    log "[INFO] Selected $romType ZIP: $selectedZip" DarkCyan
    if ($romType -eq "fastboot") {
        log "[ERROR] Fastboot ROM mode is DISABLED for taoyao! Only AOSP payload.bin OTA ZIPs are supported." Red
        exit 1
    }
    $isFastbootRom = 0
} else {
    lognl "[ERROR] No valid zip selected. Exiting.`n" Red
    exit 1
}

# extract the filename from the selected ZIP file
$zipFileName = [System.IO.Path]::GetFileNameWithoutExtension($selectedZip)
$targetFolderName = "Auto-Installer_${zipFileName}_FASTBOOT_RECOVERY"
$targetFolderPath = Join-Path $outDir $targetFolderName
$null = New-Item -Path $targetFolderPath -ItemType Directory -Force

if ($romType -eq "payload") {
    Write-Host ""
    log "[INFO] Extracting images directly from OTA ZIP..." DarkCyan
    Write-Host ""
    if (-not [string]::IsNullOrEmpty($InputPath)) {
        & $otaripperPath -l $selectedZip
        & $otaripperPath -n -o $targetFolderPath $selectedZip > $null 2>&1
    } else {
        & $otaripperPath -n -o $targetFolderPath $selectedZip
    }
    if ($LASTEXITCODE -ne 0) {
        log "[ERROR] Extraction failed!" Red
        exit 1
    }
    Get-ChildItem -Path $targetFolderPath -Directory -Filter "extracted_*" | ForEach-Object {
        Get-ChildItem -Path $_.FullName | Move-Item -Destination $targetFolderPath -Force
        Remove-Item -Path $_.FullName -Recurse -Force
    }
    $otaTimestamp = ""
    try {
        $otaMeta = (& $sevenZipPath e -so $selectedZip "META-INF/com/android/metadata" 2>$null) -join "`n"
        if ($otaMeta -match '(?m)^pre-device=(.+)$') {
            $preDev = $matches[1].Trim()
            if ($preDev -and ($preDev -notmatch 'taoyao')) {
                log "[WARNING] OTA metadata pre-device is '$preDev' (expected taoyao)!" Yellow
            } elseif ($preDev) {
                log "[SUCCESS] OTA metadata verified pre-device: $preDev" Green
            }
        }
        if ($otaMeta -match '(?m)^post-timestamp=(\d+)$') {
            $otaTimestamp = $matches[1].Trim()
        }
    } catch {}
    foreach ($reqImg in @("boot.img", "dtbo.img", "vendor_boot.img", "vbmeta.img", "vbmeta_system.img", "system.img", "vendor.img")) {
        if (-not (Test-Path (Join-Path $targetFolderPath $reqImg))) {
            log "[ERROR] Required taoyao image '$reqImg' missing after payload.bin extraction!" Red
            exit 1
        }
    }
} else {
    log "[INFO] Fastboot ROM detected. Extracting all files Please wait..." DarkCyan
    $tempExtract = Join-Path $targetFolderPath "Forge-temp"
    $null = New-Item -Path $tempExtract -ItemType Directory -Force
    & $sevenZipPath x $selectedZip "-o$tempExtract" -y > $null

    log "[INFO] Searching and moving required firmware images..." DarkCyan
    $missing = $false
    foreach ($reqFile in @("boot.img", "dtbo.img", "vendor_boot.img")) {
        $found = Get-ChildItem -Path $tempExtract -Filter $reqFile -File -Recurse | Select-Object -First 1
        if ($found) {
            Move-Item $found.FullName (Join-Path $targetFolderPath $reqFile) -Force
        } else {
            log "[ERROR] Critical file '$reqFile' not found in extracted ROM!" Red
            $missing = $true
        }
    }

    log "[INFO] Finding super image..." DarkCyan
    $foundSuper = Get-ChildItem -Path $tempExtract -Filter "super.img" -File -Recurse | Select-Object -First 1
    if ($foundSuper) {
        Move-Item $foundSuper.FullName (Join-Path $targetFolderPath "super.img") -Force
        log "[SUCCESS] Found super.img" Green
    } else {
        $compSuper = Get-ChildItem -Path $tempExtract -Filter "super.*" -File -Recurse | Select-Object -First 1
        if ($compSuper) {
            log "[INFO] Found compressed super image: $($compSuper.Name)" DarkCyan
            $localComp = Join-Path $targetFolderPath $compSuper.Name
            Move-Item $compSuper.FullName $localComp -Force
            log "[INFO] Decompressing $($compSuper.Name)" DarkCyan
            & $sevenZipPath e $localComp "-o$targetFolderPath" -y > $null
            if ($LASTEXITCODE -eq 0) {
                if (-not (Test-Path (Join-Path $targetFolderPath "super.img"))) {
                    $extSuper = Get-ChildItem -Path $targetFolderPath -Filter "super*" -File | Where-Object { $_.Name -ne $compSuper.Name } | Select-Object -First 1
                    if ($extSuper) {
                        Rename-Item $extSuper.FullName "super.img" -Force
                        log "[INFO] Renamed extracted file to super.img" DarkCyan
                    }
                }
                if (Test-Path (Join-Path $targetFolderPath "super.img")) {
                    log "[SUCCESS] Decompression succsesful." Green
                    Remove-Item $localComp -Force -ErrorAction SilentlyContinue
                } else {
                    log "[ERROR] Extraction ran but super.img could not be located." Red
                    $missing = $true
                }
            } else {
                log "[ERROR] 7zzs failed to decompress the file." Red
                $missing = $true
            }
        } else {
            log "[ERROR] Critical file 'super.img' (or compressed variant) not found!" Red
            $missing = $true
        }
    }

    log "[INFO] Deleting temporary extraction folder..." DarkCyan
    Remove-Item -Path $tempExtract -Recurse -Force -ErrorAction SilentlyContinue
    if ($missing) {
        log "[ERROR] Missing required partition images. Exiting." Red
        exit 1
    }

    log "[INFO] Unpacking super.img..." DarkCyan
    $superImgPath = Join-Path $targetFolderPath "super.img"
    $superSparsePath = Join-Path $targetFolderPath "super.sparse.img"
    & $lpunpack $superImgPath $targetFolderPath > $null 2>&1
    if ($LASTEXITCODE -eq 0) {
        log "[SUCCESS] super.img unpacked successfully." Green
    } else {
        log "[INFO] Direct unpack failed. Image is likely sparse. Converting to raw..." DarkCyan
        Move-Item $superImgPath $superSparsePath -Force
        & $simg2imgPath $superSparsePath $superImgPath
        if ($LASTEXITCODE -eq 0) {
            log "[SUCCESS] Converted sparse image to raw." Green
            Remove-Item $superSparsePath -Force -ErrorAction SilentlyContinue
            & $lpunpack $superImgPath $targetFolderPath
            if ($LASTEXITCODE -eq 0) {
                log "[SUCCESS] super.img unpacked successfully." Green
            } else {
                log "[ERROR] Failed to unpack super.img even after conversion!" Red
                exit 1
            }
        } else {
            log "[ERROR] Failed to convert sparse image! (simg2img failed)" Red
            exit 1
        }
    }
    Remove-Item -Path $superImgPath -Force -ErrorAction SilentlyContinue
    Get-ChildItem -Path $targetFolderPath -Filter "*_b.img" -File | Where-Object { $_.Length -eq 0 } | Remove-Item -Force
    log "[SUCCESS] Fastboot images prepared." Green
}

log "[SUCCESS] Extraction completed." Green

log "[INFO] Renaming partition images for super.img..." DarkCyan
$partNames = @("system", "vendor", "mi_ext", "odm", "system_ext", "product")
foreach ($pName in $partNames) {
    $src = Join-Path $targetFolderPath "$pName.img"
    if (Test-Path $src) {
        Move-Item $src (Join-Path $targetFolderPath "${pName}_a.img") -Force
    }
}

$partFiles = @()
foreach ($pName in $partNames) {
    $f = Join-Path $targetFolderPath "${pName}_a.img"
    if (Test-Path $f) { $partFiles += Get-Item $f }
}

if (-not [string]::IsNullOrEmpty($ConfigPath) -and (Test-Path $ConfigPath)) {
    $verifySuper = 0
    $vm = Select-String -Path $ConfigPath -Pattern '^VERIFY_SUPER=([01])'
    if ($vm) { $verifySuper = [int]$vm.Matches[0].Groups[1].Value }
} else {
    print "`nVerify super.img integrity? (Extracts & hashes to ensure no corruption, but takes MUCH longer):"
    print "1) Yes (Slower, but safe)"
    print "2) No (Blazing fast, skips verification)`n"
    do {
        $vc = Prompt "Enter the number (1-2): "
        if ($vc -eq "1") { $verifySuper = 1; break }
        if ($vc -eq "2") { $verifySuper = 0; break }
        print "Invalid input. Please enter 1 or 2.`n" Red
    } while ($true)
}

$origHashMap = @{}
if ($verifySuper -eq 1) {
    log "[INFO] Generating original checksums..." DarkCyan
    foreach ($pf in $partFiles) {
        $origHashMap[$pf.Name] = (Get-FileHash $pf.FullName -Algorithm SHA256).Hash.ToLower()
    }
    print "[SUCCESS] Checksums generated." Green
}

if ($partFiles.Count -eq 0) {
    log "[ERROR] No dynamic partition images found for super.img!" Red
    exit 1
}
log "[INFO] Calculating total partition size with buffer..." DarkCyan
[long]$sumBytes = [long](($partFiles | Measure-Object -Property Length -Sum).Sum)
[long]$maxGroupSize = 9122611200L
[long]$maxSuperSize = 9126805504L
if ($sumBytes -gt $maxGroupSize) {
    log "[ERROR] Combined dynamic partitions ($sumBytes bytes) exceed taoyao qti_dynamic_partitions limit ($maxGroupSize bytes)!" Red
    exit 1
}
[long]$totalSize = [Math]::Min($sumBytes + (24L * 1024L * 1024L), $maxSuperSize)
print "Total size (with buffer, capped at super): $totalSize"

lognl "[INFO] Creating super.img...`n" DarkCyan
$lpArgs = @(
    "--metadata-size", "65536",
    "--metadata-slots", "3",
    "--device", "super:9126805504",
    "--super-name", "super",
    "--group", "qti_dynamic_partitions_a:9122611200",
    "--group", "qti_dynamic_partitions_b:9122611200"
)
$orderedParts = @("mi_ext", "odm", "product", "system", "system_ext", "vendor")
foreach ($op in $orderedParts) {
    $imgFile = Join-Path $targetFolderPath "${op}_a.img"
    if (Test-Path $imgFile) {
        $sz = (Get-Item $imgFile).Length
        $lpArgs += @(
            "--partition", "${op}_a:readonly:${sz}:qti_dynamic_partitions_a", "--image", "${op}_a=$imgFile",
            "--partition", "${op}_b:readonly:0:qti_dynamic_partitions_b"
        )
    }
}
$lpArgs += @("--virtual-ab", "--output", (Join-Path $targetFolderPath "super.img"))
& $lpmake @lpArgs
if ($LASTEXITCODE -ne 0) {
    log "[ERROR] lpmake failed!" Red
    exit 1
}
log "[SUCCESS] super.img created." Green

log "[INFO] Truncating super.img..." DarkCyan
& $busyboxPath truncate -s "$totalSize" (Join-Path $targetFolderPath "super.img")
if ($LASTEXITCODE -eq 0) {
    print "[SUCCESS] Truncation complete." Green
} else {
    log "[ERROR] Truncation failed!" Red
    exit 1
}

log "[INFO] Cleaning up extracted img's..." DarkCyan
foreach ($pf in $partFiles) {
    Remove-Item $pf.FullName -Force
}
print "[SUCCESS] Cleanup complete." Green

if ($verifySuper -eq 1) {
    log "[INFO] Verifying super.img integrity (Extract & Hash)..." DarkCyan
    $superExtDir = Join-Path $targetFolderPath "super_extracted"
    $null = New-Item -Path $superExtDir -ItemType Directory -Force
    & $lpunpack (Join-Path $targetFolderPath "super.img") $superExtDir
    if ($LASTEXITCODE -ne 0) {
        log "[ERROR] Extraction failed!" Red
        exit 1
    }
    print "[SUCCESS] super.img extracted." Green

    log "[INFO] Generating new checksums..." DarkCyan
    foreach ($pfName in $origHashMap.Keys) {
        $extFile = Join-Path $superExtDir $pfName
        if (Test-Path $extFile) {
            $newHash = (Get-FileHash $extFile -Algorithm SHA256).Hash.ToLower()
            if ($newHash -ne $origHashMap[$pfName]) {
                log "[ERROR] super.img checksum mismatch detected for $pfName! Aborting." Red
                exit 1
            }
        } else {
            log "[ERROR] Missing partition $pfName after super.img unpack! Aborting." Red
            exit 1
        }
    }
    print "[SUCCESS] Checksums generated." Green
    log "[INFO] Normalizing checksums for comparison..." DarkCyan
    log "[INFO] Comparing checksums..." DarkCyan
    print "[SUCCESS] Checksum comparison complete." Green
    log "[INFO] Cleaning up verification files..." DarkCyan
    Remove-Item $superExtDir -Recurse -Force
    print "[SUCCESS] Verification cleanup complete." Green
} else {
    log "[INFO] Skipping super.img verification (Fast Mode enabled)." DarkCyan
}

log "[COMPLETED] super.img prepared to use in fastboot/recovery!" Yellow

lognl "[INFO] Now will contrust folder/files and Download Scripts as required for Auto Installer!`n" Yellow
$imagesFolderPath = Join-Path $targetFolderPath "images"
$androidMetaDir = Join-Path $targetFolderPath "META-INF\com\google\android"
$arktMetaDir = Join-Path $targetFolderPath "META-INF\com\arkt"
$winPtDir = Join-Path $targetFolderPath "bin\windows\platform-tools"
$winLogDir = Join-Path $targetFolderPath "bin\windows\log-tool"
$linPtDir = Join-Path $targetFolderPath "bin\linux\platform-tools"
$rootApkDir = Join-Path $targetFolderPath "ROOT_APK_INSTALL_THIS_ONLY"

$null = New-Item -Path $imagesFolderPath, $androidMetaDir, $arktMetaDir, $winPtDir, $winLogDir, $linPtDir -ItemType Directory -Force
Get-ChildItem -Path $targetFolderPath -Filter *.img -File | ForEach-Object {
    Move-Item $_.FullName (Join-Path $imagesFolderPath $_.Name) -Force
}

Download-WithFallback "$BaseUrl/files/empty_frp.img" "$BaseUrl/files/empty_frp.img" (Join-Path $imagesFolderPath "empty_frp.img") "empty_frp.img" | Out-Null

foreach ($binName in @("7zzs", "bootctl", "imgflash", "busybox", "dmsetup", "make_f2fs", "mke2fs")) {
    Download-WithFallback "$BaseUrl/auto-installer-scripts/bin/$binName" "$BaseUrl/auto-installer-scripts/bin/$binName" (Join-Path $arktMetaDir $binName) $binName | Out-Null
}

if ($isFastbootRom -eq 1) {
    log "[ERROR] Fastboot ROM mode is DISABLED for taoyao because bundled files/fw.zip contains nabu bootloader firmware!" Red
    log "[ERROR] Use a payload.bin Recovery/OTA ROM ZIP instead." Red
    exit 1
} else {
    $scriptBaseUrl = "$BaseUrl/auto-installer-scripts"
    $prefix = ""
}

Download-WithFallback "$scriptBaseUrl/update-binary" "$scriptBaseUrl/update-binary" (Join-Path $androidMetaDir "update-binary") "${prefix}update-binary" | Out-Null
Download-WithFallback "$scriptBaseUrl/updater-script" "$scriptBaseUrl/updater-script" (Join-Path $androidMetaDir "updater-script") "${prefix}updater-script" | Out-Null

$confFile = Join-Path $targetFolderPath "META-INF\autoinstaller.conf"
Download-WithFallback "$BaseUrl/auto-installer-scripts/autoinstaller.conf" "$BaseUrl/auto-installer-scripts/autoinstaller.conf" $confFile "autoinstaller.conf" | Out-Null

foreach ($hostScript in @("install_forge_linux.sh", "install_forge_windows.bat", "update_forge_linux.sh", "update_forge_windows.bat")) {
    Download-WithFallback "$scriptBaseUrl/$hostScript" "$scriptBaseUrl/$hostScript" (Join-Path $targetFolderPath $hostScript) "${prefix}$hostScript" | Out-Null
}

nl 2
lognl "[INFO] Downloading Platform-tools and required tools for Auto-Installer-Forge script..." Cyan
$linPtZip = Join-Path $targetFolderPath "bin\linux\platform-tools-linux.zip"
$winPtZip = Join-Path $targetFolderPath "bin\windows\platform-tools-windows.zip"
$teeZip = Join-Path $targetFolderPath "bin\windows\tee.zip"

Download-WithFallback "$BaseUrl/files/platform-tools-latest-linux.zip" "$BaseUrl/files/platform-tools-latest-linux.zip" $linPtZip "platform-tools-latest-linux.zip" | Out-Null
print "[INFO] Extracting Linux platform-tools..." DarkCyan
& $sevenZipPath x $linPtZip "-o$(Join-Path $targetFolderPath 'bin\linux')" -y > $null
if ($LASTEXITCODE -ne 0) { log "[ERROR] Failed to extract Linux platform-tools!" Red; exit 1 }
log "[SUCCESS] Linux platform-tools extracted.`n" Green

Download-WithFallback "$BaseUrl/files/platform-tools-latest-windows.zip" "$BaseUrl/files/platform-tools-latest-windows.zip" $winPtZip "platform-tools-latest-windows.zip" | Out-Null
print "[INFO] Extracting Windows platform-tools..." DarkCyan
& $sevenZipPath x $winPtZip "-o$(Join-Path $targetFolderPath 'bin\windows')" -y > $null
if ($LASTEXITCODE -ne 0) { log "[ERROR] Failed to extract Windows platform-tools!" Red; exit 1 }
log "[SUCCESS] Windows platform-tools extracted.`n" Green

Download-WithFallback "https://github.com/dEajL3kA/tee-win32/releases/download/1.3.3/tee-win32.2023-11-27.zip" "$BaseUrl/files/tee-win32.2023-11-27.zip" $teeZip "tee-win32.2023-11-27.zip" | Out-Null
print "[INFO] Extracting tee for logging in windows..." DarkCyan
& $sevenZipPath x $teeZip "-o$winLogDir" -y > $null
if ($LASTEXITCODE -ne 0) { log "[ERROR] Failed to extract Windows tee!" Red; exit 1 }
log "[SUCCESS] TEE for windows extracted." Green

if (-not [string]::IsNullOrEmpty($ConfigPath) -and (Test-Path $ConfigPath)) {
    print "Replacing $confFile from $ConfigPath"
    Copy-Item -Path $ConfigPath -Destination $confFile -Force
} else {
    print "`nUsing default $confFile"
}

Patch-TwrpRecovery -ConfArg $ConfigPath -TargetFolder $targetFolderPath -ImagesDir $imagesFolderPath
log "[INFO] Pure hybrid mode: skipping Magisk boot patching and Magisk APK bundling." DarkCyan

Update-HashPairs -ConfFile $confFile -ImagesDir $imagesFolderPath

# Extract build date
log "[INFO] Detecting build date..." DarkCyan
$parsedBuildDate = ""
if ($isFastbootRom -eq 1) {
    log "[INFO] Fastboot ROM detected. Reading ZIP metadata..." DarkCyan
    try {
        $superLine = (& $sevenZipPath l $selectedZip 2>$null) | Where-Object { $_ -match 'super\.(img|zst|img\.zst)' } | Select-Object -First 1
        if ($superLine -and $superLine -match '^\s*(\d{4}-\d{2}-\d{2})\s+') {
            $dt = [DateTime]::ParseExact($matches[1], "yyyy-MM-dd", [System.Globalization.CultureInfo]::InvariantCulture)
            $parsedBuildDate = $dt.ToString("dd MMM yyyy", [System.Globalization.CultureInfo]::InvariantCulture)
        }
    } catch {}
    print "Parsed date (Metadata): $parsedBuildDate"
} else {
    log "[INFO] Extracting build date from ROM..`n" DarkCyan
    if (-not [string]::IsNullOrEmpty($otaTimestamp)) {
        try {
            $dt = [DateTimeOffset]::FromUnixTimeSeconds([long]$otaTimestamp).UtcDateTime
            $parsedBuildDate = $dt.ToString("dd MMM yyyy", [System.Globalization.CultureInfo]::InvariantCulture)
        } catch {}
    }
    if ([string]::IsNullOrEmpty($parsedBuildDate)) {
        $superUnix = (Join-Path $imagesFolderPath "super.img") -replace '\\', '/'
        $bb = $busyboxPath -replace '\\', '/'
        $rawBd = & $busyboxPath sh -c "'$bb' strings '$superUnix' | '$bb' grep -m 1 'build.date=' | '$bb' cut -d'=' -f2" 2>$null
        if ($rawBd) {
            $cleaned = ($rawBd -creplace '\s+[A-Z]{2,5}\s+', ' ' -replace '\s+', ' ').Trim()
            try {
                $dt = [DateTime]::ParseExact($cleaned, "ddd MMM d HH:mm:ss yyyy", [System.Globalization.CultureInfo]::InvariantCulture)
                $parsedBuildDate = $dt.ToString("dd MMM yyyy", [System.Globalization.CultureInfo]::InvariantCulture)
            } catch {}
        }
    }
    print "Parsed date: $parsedBuildDate"
}
if (-not [string]::IsNullOrEmpty($parsedBuildDate)) {
    Update-Field -ConfFile $confFile -Field "BUILD_DATE" -Label "Build date" -DirectValue $parsedBuildDate
}

lognl "[SUCCESS] Auto-Installer-Forge files processing finished!" Cyan
log "[INFO] Now, let's update configration file for this rom!`n`n" Yellow

$rootType = 5
if (-not [string]::IsNullOrEmpty($ConfigPath) -and (Test-Path $ConfigPath)) {
    log "[INFO] using config from $ConfigPath" DarkCyan
    $rm = Select-String -Path $confFile -Pattern '^ROOT_TYPE=(\d+)'
    if ($rm) { $rootType = [int]$rm.Matches[0].Groups[1].Value }
} else {
    #Update-Field $confFile "DEVICE_CODE" "Device code"
    Update-Field -ConfFile $confFile -Field "ROM_NAME" -Label "ROM name"
    Update-Field -ConfFile $confFile -Field "ROM_MAINTAINER" -Label "ROM maintainer"
    Update-Field -ConfFile $confFile -Field "ANDROID_VER" -Label "Android version"
    Update-Field -ConfFile $confFile -Field "DEVICE_NAME" -Label "Device name"
    Update-Field -ConfFile $confFile -Field "BUILD_DATE" -Label "Build date"
    Update-Field -ConfFile $confFile -Field "SECURITY_PATCH" -Label "Security patch"
    Update-Field -ConfFile $confFile -Field "ROM_VERSION" -Label "ROM Build version"

    print "`nChoose root method present in ROM:`n"
    print "0) With root (KSU-N - Kernel SU NEXT v3.3.0)"
    print "1) With root (KSU-N - Kernel SU NEXT v1.1.1)"
    print "2) With root (KSU - Kernel SU v1.0.5-80-legacy)"
    print "3) With root (KSU - Kernel SU v1.0.1)"
    print "4) With root (SukiSU-Ultra)"
    print "5) Without root`n"
    do {
        $rtSel = Prompt "Enter the number (0-5): "
        if ($rtSel -match '^[0-5]$') {
            $rootType = [int]$rtSel
            break
        }
        print "Invalid input. Please enter a number from 0 to 5.`n" Red
    } while ($true)

    print "`nChoose the default behavior when flashing ROM via recovery:`n"
    print "1) Dirty Flash (Update only - keeps user data)"
    print "2) Clean Flash (Factory reset - wipes all data)`n"
    do {
        $fSel = Prompt "Enter the number (1-2): "
        if ($fSel -eq "1" -or $fSel -eq "2") { break }
        print "Invalid input. Please enter 1 or 2.`n" Red
    } while ($true)
    $fmtDefault = if ($fSel -eq "1") { 0 } else { 1 }
    $cTxt = Get-Content $confFile -Raw -Encoding UTF8
    $cTxt = [regex]::Replace($cTxt, '(?m)^FORMAT_DEFAULT=.*', "FORMAT_DEFAULT=$fmtDefault  # set 1 if want format default selected")
    Write-Utf8NoBom -Path $confFile -Content ($cTxt -replace "`r`n", "`n")
}
$cTxt2 = Get-Content $confFile -Raw -Encoding UTF8
$cTxt2 = [regex]::Replace($cTxt2, '(?m)^VERIFY_SUPER=.*', "VERIFY_SUPER=$verifySuper  # set 1 to enable slow super.img extraction and hashing")
Write-Utf8NoBom -Path $confFile -Content ($cTxt2 -replace "`r`n", "`n")

if ($rootType -in 0..4) { $null = New-Item -Path $rootApkDir -ItemType Directory -Force }
switch ($rootType) {
    0 {
        $rootStr = "Root with (KSU-N - Kernel SU NEXT v3.3.0)"
        log "[INFO] Selected Kernel SU NEXT v3.3.0, Downloading APK..." DarkCyan
        Download-WithFallback "https://github.com/KernelSU-Next/KernelSU-Next/releases/download/v3.3.0/KernelSU_Next_v3.3.0-spoofed_33214-release.apk" "$BaseUrl/files/KernelSU_Next_v3.3.0.apk" (Join-Path $rootApkDir "KernelSU_Next_v3.3.0.apk") "KernelSU_Next_v3.3.0.apk" | Out-Null
    }
    1 {
        $rootStr = "Root with (KSU-N - Kernel SU NEXT v1.1.1)"
        log "[INFO] Selected Kernel SU NEXT v1.1.1, Downloading APK..." DarkCyan
        Download-WithFallback "https://github.com/KernelSU-Next/KernelSU-Next/releases/download/v1.1.1/KernelSU_Next_v1.1.1_12851-release.apk" "$BaseUrl/files/KernelSU_Next_v1.1.1.apk" (Join-Path $rootApkDir "KernelSU_Next_v1.1.1.apk") "KernelSU_Next_v1.1.1.apk" | Out-Null
    }
    2 {
        $rootStr = "Root with (KSU - Kernel SU v1.0.5-80-legacy)"
        log "[INFO] Selected Kernel SU v1.0.5-80-legacy, Downloading APK..." DarkCyan
        Download-WithFallback "https://github.com/rsuntk/KernelSU/releases/download/v1.0.5-80-legacy/KernelSU_v1.0.5-80-legacy_12328-release.apk" "$BaseUrl/files/KernelSU_v1.0.5-80-legacy.apk" (Join-Path $rootApkDir "KernelSU_v1.0.5-80-legacy.apk") "KernelSU_v1.0.5-80-legacy.apk" | Out-Null
    }
    3 {
        $rootStr = "Root with (KSU - Kernel SU v1.0.1)"
        log "[INFO] Selected Kernel SU v1.0.1, Downloading APK..." DarkCyan
        Download-WithFallback "https://github.com/tiann/KernelSU/releases/download/v1.0.1/KernelSU_v1.0.1_11928-release.apk" "$BaseUrl/files/KernelSU_v1.0.1.apk" (Join-Path $rootApkDir "KernelSU_v1.0.1.apk") "KernelSU_v1.0.1.apk" | Out-Null
    }
    4 {
        $rootStr = "Root with (SukiSU-Ultra)"
        log "[INFO] Selected SukiSU-Ultra, Downloading APK..." DarkCyan
        Download-WithFallback "https://github.com/SukiSU-Ultra/SukiSU-Ultra/releases/download/v3.1.6/SukiSU_v3.1.6_13165-release.apk" "$BaseUrl/files/SukiSU_v3.1.6.apk" (Join-Path $rootApkDir "SukiSU_v3.1.6.apk") "SukiSU_v3.1.6.apk" | Out-Null
    }
    5 {
        $rootStr = "Without root"
    }
    default {
        $rootStr = "Without root"
    }
}

Rename-InstallerScripts -ConfFile $confFile -TargetDir $targetFolderPath -RootString $rootStr

log "[INFO] Cleaning up..." DarkCyan
Remove-Item -Path $linPtZip, $winPtZip, $teeZip -Force -ErrorAction SilentlyContinue
Remove-Item -Path $binsDir -Recurse -Force -ErrorAction SilentlyContinue
print "[SUCCESS] Cleanup complete." Green

log "[NOTE] you can also change configrations in META-INF/autoinstaller.conf file anytime!" Yellow
log "[COMPLETED] Auto-Installer-Forge process finished successfully!`n" Yellow
if (Test-Path $rootApkDir) {
    if ((Get-ChildItem -Path $rootApkDir -Force | Measure-Object).Count -eq 0) {
        Remove-Item -Path $rootApkDir -Force -ErrorAction SilentlyContinue
    }
}
try {
    Write-Utf8NoBom -Path (Join-Path $OriginalDir "final_product_path.txt") -Content ($targetFolderPath + "`n")
} catch {
    Write-Utf8NoBom -Path (Join-Path $outDir "final_product_path.txt") -Content ($targetFolderPath + "`n")
}
exit 0
