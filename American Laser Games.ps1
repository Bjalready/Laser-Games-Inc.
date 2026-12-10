[CmdletBinding()]
param (
    [string]$EmuPath = ".\usr\bin\hypseus.exe",
    [string]$XmlPath = ".\usr\share\games\alg\American Laser Games.xml",
    [string]$GamesBaseDir = ".\usr\share\games\alg",
    [string]$XpadderExe = ".\usr\bin\xpadder.exe",
    [string]$XpadderProfile = ".\etc\xpadder\alg.xpadderprofile",
    [string]$ExtraArgs = "-fullscreen -nohwaccel"
)

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

$AppRoot = if (-not [string]::IsNullOrWhiteSpace($PSScriptRoot)) {
    $PSScriptRoot
} else {
    [System.IO.Path]::GetDirectoryName([System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName)
}

function Resolve-PortablePath {
    param ([string]$TargetPath)
    if ([string]::IsNullOrWhiteSpace($TargetPath)) { return "" }
    if ([System.IO.Path]::IsPathRooted($TargetPath)) {
        return [System.IO.Path]::GetFullPath($TargetPath)
    }
    return [System.IO.Path]::GetFullPath((Join-Path -Path $AppRoot -ChildPath $TargetPath))
}

function Test-IsFramefile {
    param ([string]$FilePath)
    try {
        $Lines = Get-Content -Path $FilePath -TotalCount 15 -ErrorAction Stop | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
        if ($Lines.Count -lt 2) { return $false }
        return (($Lines | Where-Object { $_ -match "^\s*\d+\s+.*\.(m2v|mpg|mpeg|ogg|mp4|avi|mkv|webm|dat)" }).Count -gt 0)
    }
    catch { return $false }
}

function Repair-SingeScripts {
    param ([string]$GameDir)
    if (-not (Test-Path -Path $GameDir -PathType Container)) { return }

    $SingeFiles = Get-ChildItem -Path $GameDir -Recurse -File -Filter "*.singe" -ErrorAction SilentlyContinue

    foreach ($File in $SingeFiles) {
        $BakFile = "$($File.FullName).bak"
        $Content = if (Test-Path -Path $BakFile -PathType Leaf) {
            Get-Content -Path $BakFile -Raw -Encoding ASCII -ErrorAction SilentlyContinue
        } else {
            Get-Content -Path $File.FullName -Raw -Encoding ASCII -ErrorAction SilentlyContinue
        }
        if ([string]::IsNullOrEmpty($Content)) { continue }

        # Normalisation en chemin relatif "singe/" compatible avec la jonction NTFS
        $Updated = $Content -replace '(?i)[a-z]:[/\\]Hyperspin[/\\]Games[/\\]American Laser Games[/\\]', "singe/"
        $Updated = $Updated -replace '(?i)[a-z]:[/\\][^"''\r\n]*?[/\\]usr[/\\]share[/\\]games[/\\]alg[/\\]', "singe/"
        
        $CurrentDiskContent = Get-Content -Path $File.FullName -Raw -Encoding ASCII -ErrorAction SilentlyContinue
        if ($Updated -ne $CurrentDiskContent) {
            if (-not (Test-Path -Path $BakFile)) { Copy-Item -Path $File.FullName -Destination $BakFile -Force }
            Set-Content -Path $File.FullName -Value $Updated -Encoding ASCII -NoNewline -Force
        }
    }
}

# --- Initialisation des repertoires ---
$EtcDir             = Resolve-PortablePath ".\etc\hypseus"
$EtcXpadderDir      = Resolve-PortablePath ".\etc\xpadder"
$VarDir             = Resolve-PortablePath ".\var\hypseus"
$LogDir             = Resolve-PortablePath ".\var\log"
$FullGamesBaseDir   = Resolve-PortablePath $GamesBaseDir
$FullEmuPath        = Resolve-PortablePath $EmuPath
$FullXmlPath        = Resolve-PortablePath $XmlPath
$FullXpadderExe     = Resolve-PortablePath $XpadderExe
$FullXpadderProfile = Resolve-PortablePath $XpadderProfile

foreach ($Dir in @($EtcDir, $EtcXpadderDir, $VarDir, $LogDir, $FullGamesBaseDir)) {
    if (-not (Test-Path -Path $Dir -PathType Container)) {
        New-Item -Path $Dir -ItemType Directory -Force | Out-Null
    }
}

if (-not (Test-Path -Path $FullEmuPath -PathType Leaf)) {
    $AutoEmu = Get-ChildItem -Path $AppRoot -Recurse -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -in "hypseus.exe", "daphne.exe" } | Select-Object -First 1
    if ($AutoEmu) { $FullEmuPath = $AutoEmu.FullName }
}

if (-not (Test-Path -Path $FullXmlPath -PathType Leaf)) {
    $DefaultXml = @"
<menu>
	<header><listname>American Laser Games</listname><lastlistupdate>01/01/2020</lastlistupdate></header>
	<game name="crimepatrol" index="true" image="c"><description>Crime Patrol</description><year>1993</year><enabled>Yes</enabled></game>
	<game name="drugwars" index="" image=""><description>Crime Patrol 2: Drug Wars</description><year>1993</year><enabled>Yes</enabled></game>
	<game name="fastdraw" index="" image=""><description>Fast Draw Showdown</description><year>1994</year><enabled>Yes</enabled></game>
	<game name="gallagher" index="" image=""><description>Gallagher's Gallery</description><year>1992</year><enabled>Yes</enabled></game>
	<game name="maddog" index="true" image="m"><description>Mad Dog McCree</description><year>1990</year><enabled>Yes</enabled></game>
	<game name="maddog2" index="" image=""><description>Mad Dog McCree II: The Lost Gold</description><year>1992</year><enabled>Yes</enabled></game>
	<game name="spacepirates" index="true" image="s"><description>Space Pirates</description><year>1992</year><enabled>Yes</enabled></game>
	<game name="lbh" index="true" image="t"><description>The Last Bounty Hunter</description><year>1994</year><enabled>Yes</enabled></game>
	<game name="johnnyrock" index="true" image="w"><description>Who Shot Johnny Rock?</description><year>1991</year><enabled>Yes</enabled></game>
</menu>
"@
    Set-Content -Path $FullXmlPath -Value $DefaultXml -Encoding ASCII -Force
}

function Get-GamesCatalog {
    [xml]$XmlData = Get-Content -Path $FullXmlPath -Encoding ASCII
    $Games = @($XmlData.menu.game | Where-Object { $_.enabled -eq "Yes" })

    $AliasMap = @{
        "crimepatrol"  = @("crimepatrol", "cp1", "cp")
        "drugwars"     = @("drugwars", "cp2", "crimepatrol2")
        "fastdraw"     = @("fastdraw", "fds")
        "gallagher"    = @("gallagher", "gg")
        "maddog"       = @("maddog", "maddog1", "mdm", "mdm1")
        "maddog2"      = @("maddog2", "mdm2")
        "spacepirates" = @("spacepirates", "sp")
        "lbh"          = @("lbh", "bounty", "lastbountyhunter")
        "johnnyrock"   = @("johnnyrock", "wsjr")
    }

    $AllFramefiles = @(Get-ChildItem -Path $FullGamesBaseDir -Recurse -File -Filter "*.txt" -ErrorAction SilentlyContinue | Where-Object { Test-IsFramefile -FilePath $_.FullName })
    $AllSingeFiles = @(Get-ChildItem -Path $FullGamesBaseDir -Recurse -File -Filter "*.singe" -ErrorAction SilentlyContinue)
    $AllZipFiles   = @(Get-ChildItem -Path $FullGamesBaseDir -Recurse -File -Filter "*.zip" -ErrorAction SilentlyContinue)

    $Catalog = @()
    foreach ($G in $Games) {
        $ShortName = $G.name
        $Patterns  = if ($AliasMap.ContainsKey($ShortName)) { $AliasMap[$ShortName] } else { @($ShortName) }

        $FoundTxt = $AllFramefiles | Where-Object {
            $F = $_
            ($Patterns | Where-Object { $F.BaseName -like "*$_*" -or $F.Directory.Name -like "*$_*" }).Count -gt 0
        } | Sort-Object { $_.BaseName -eq $ShortName } -Descending | Select-Object -First 1

        $FoundSinge = $AllSingeFiles | Where-Object {
            $S = $_
            ($Patterns | Where-Object { $S.BaseName -like "*$_*" -or $S.Directory.Name -like "*$_*" }).Count -gt 0
        } | Sort-Object { $_.BaseName -eq $ShortName } -Descending | Select-Object -First 1

        $FoundZip = if (-not $FoundTxt) {
            $AllZipFiles | Where-Object {
                $Z = $_
                ($Patterns | Where-Object { $Z.BaseName -like "*$_*" }).Count -gt 0
            } | Select-Object -First 1
        } else { $null }

        $StatusTag = "[MANQUANT]"
        if ($FoundTxt) { $StatusTag = if ($FoundSinge) { "[OK - SINGE]" } else { "[OK - VLDP]" } }
        elseif ($FoundZip) { $StatusTag = "[ZIP]" }

        $Catalog += [PSCustomObject]@{
            Display     = ("{0,-34} ({1})  {2}" -f $G.description, $G.year, $StatusTag)
            ShortName   = $ShortName
            Status      = $StatusTag
            FilePath    = if ($FoundTxt) { $FoundTxt.FullName } else { "" }
            SingePath   = if ($FoundSinge) { $FoundSinge.FullName } else { "" }
            ZipPath     = if ($FoundZip) { $FoundZip.FullName } else { "" }
            FallbackTxt = Join-Path -Path $FullGamesBaseDir -ChildPath "$ShortName\$ShortName.txt"
        }
    }
    return $Catalog
}
# --- Palette & UI ---
$ColorBgMain   = [System.Drawing.Color]::FromArgb(24, 28, 36)
$ColorBgPanel  = [System.Drawing.Color]::FromArgb(34, 40, 52)
$ColorFedora   = [System.Drawing.Color]::FromArgb(81, 162, 218)
$ColorAccent   = [System.Drawing.Color]::FromArgb(60, 110, 180)
$ColorText     = [System.Drawing.Color]::FromArgb(235, 240, 245)
$ColorLogBg    = [System.Drawing.Color]::FromArgb(14, 17, 22)

$FontTitle     = New-Object System.Drawing.Font("Consolas", 13, [System.Drawing.FontStyle]::Bold)
$FontMono      = New-Object System.Drawing.Font("Consolas", 9.5)
$FontUi        = New-Object System.Drawing.Font("Segoe UI", 9.5)
$FontUiBold    = New-Object System.Drawing.Font("Segoe UI", 9.5, [System.Drawing.FontStyle]::Bold)

$Form = New-Object System.Windows.Forms.Form
$Form.Text = "American Laser Games - fedoraremix -s"
$Form.Size = New-Object System.Drawing.Size(880, 640)
$Form.StartPosition = "CenterScreen"
$Form.FormBorderStyle = "FixedDialog"
$Form.MaximizeBox = $false
$Form.BackColor = $ColorBgMain
$Form.ForeColor = $ColorText

# Logo Sinden (Conversion Base64 -> Bitmap)
$SindenBase64 = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAeCAYAAABqpJ3BAAABSElEQVR42u1WOw7CMAy1q4xIZeMA7D0CM0MHbsAROiBxCKQOjIy9AUMHZo7AzgG6Ual7WDAyIQ3QpiJGvKWVkzbPfv4E4NewOmktiZviC3mCaG7OE8Qh37s6QVyRjPtDLSpTFvMY8gQx4saqLKAqC1GORN84lIL07tOFhxSiDybpMvjIV2UBzTHD31JAEkgBZUZFGlDCALOB5oDiRilptJjHzwpwJXw5cl6PEQBgurlon+T5jUF9evg7pGiPb0dM8k4H+oCI+lTARn7wFBoqbQZXoGtr7nIDUK8ON39q2m0kJ+nyPmi4fTTbagB4svM1Lw5wUm1R/DS6LvJ9oGwDou9QM2uoL/n9oYbVSWtbHSjXlOsKIszTwnfkW7vQNzGabbWrkG3dKALhCMqB5pihqzlQLfwVCEkF8QqoEEndWm7rLNqV8EcwuAKVhvYqlAgltAAAAABJRU5ErkJggg=="
$ImgBytes  = [Convert]::FromBase64String($SindenBase64)
$MemStream = New-Object System.IO.MemoryStream(, $ImgBytes)
$Bmp       = [System.Drawing.Bitmap]::FromStream($MemStream)

# Bandeau En-tete
$HeaderPanel = New-Object System.Windows.Forms.Panel
$HeaderPanel.Location = New-Object System.Drawing.Point(0, 0)
$HeaderPanel.Size = New-Object System.Drawing.Size(880, 52)
$HeaderPanel.BackColor = $ColorAccent

$PicLogo = New-Object System.Windows.Forms.PictureBox
$PicLogo.Location = New-Object System.Drawing.Point(16, 11)
$PicLogo.Size = New-Object System.Drawing.Size(48, 30)
$PicLogo.Image = $Bmp
$PicLogo.Add_Paint({
    param($sender, $e)
    $ImgToDraw = if ($null -ne $sender.Image) { $sender.Image } else { $Bmp }
    if ($null -ne $ImgToDraw) {
        $e.Graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
        $e.Graphics.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::Half
        $e.Graphics.Clear($ColorAccent)
        $e.Graphics.DrawImage($ImgToDraw, 0, 0, $sender.Width, $sender.Height)
    }
})
$HeaderPanel.Controls.Add($PicLogo)

$LblHeader = New-Object System.Windows.Forms.Label
$LblHeader.Text = "LASER GAMES, INC. // FEDORA REMIX"
$LblHeader.Font = $FontTitle
$LblHeader.ForeColor = [System.Drawing.Color]::White
$LblHeader.AutoSize = $false
$LblHeader.Location = New-Object System.Drawing.Point(74, 0)
$LblHeader.Size = New-Object System.Drawing.Size(790, 52)
$LblHeader.TextAlign = "MiddleLeft"
$HeaderPanel.Controls.Add($LblHeader)

$Form.Controls.Add($HeaderPanel)

# Liste des jeux (Gauche)
$LblGames = New-Object System.Windows.Forms.Label
$LblGames.Text = "CATALOGUE DES JEUX (usr\share\games\alg)"
$LblGames.Font = $FontUiBold
$LblGames.ForeColor = $ColorFedora
$LblGames.Location = New-Object System.Drawing.Point(16, 65)
$LblGames.Size = New-Object System.Drawing.Size(480, 20)
$Form.Controls.Add($LblGames)

$ListGames = New-Object System.Windows.Forms.ListBox
$ListGames.Location = New-Object System.Drawing.Point(16, 88)
$ListGames.Size = New-Object System.Drawing.Size(490, 225)
$ListGames.BackColor = $ColorBgPanel
$ListGames.ForeColor = $ColorText
$ListGames.Font = $FontMono
$ListGames.BorderStyle = "FixedSingle"
$Form.Controls.Add($ListGames)

# Panneau Controle & Aide Touches (Droite)
$GrpMode = New-Object System.Windows.Forms.GroupBox
$GrpMode.Text = " Mode de controle & Calibrage "
$GrpMode.Font = $FontUiBold
$GrpMode.ForeColor = $ColorFedora
$GrpMode.Location = New-Object System.Drawing.Point(520, 65)
$GrpMode.Size = New-Object System.Drawing.Size(332, 110)

$RbLightgun = New-Object System.Windows.Forms.RadioButton
$RbLightgun.Text = "Lightgun (RawInput + Mire masquee)"
$RbLightgun.Font = $FontUi
$RbLightgun.ForeColor = $ColorText
$RbLightgun.Location = New-Object System.Drawing.Point(14, 24)
$RbLightgun.Size = New-Object System.Drawing.Size(305, 22)
$RbLightgun.Checked = $true

$RbMouse = New-Object System.Windows.Forms.RadioButton
$RbMouse.Text = "Souris / Trackball (RawInput + Mire)"
$RbMouse.Font = $FontUi
$RbMouse.ForeColor = $ColorText
$RbMouse.Location = New-Object System.Drawing.Point(14, 50)
$RbMouse.Size = New-Object System.Drawing.Size(305, 22)

$RbJoypad = New-Object System.Windows.Forms.RadioButton
$RbJoypad.Text = "Joypad Arcade (Profil Xpadder + Mire)"
$RbJoypad.Font = $FontUi
$RbJoypad.ForeColor = $ColorText
$RbJoypad.Location = New-Object System.Drawing.Point(14, 76)
$RbJoypad.Size = New-Object System.Drawing.Size(305, 22)

$GrpMode.Controls.AddRange(@($RbLightgun, $RbMouse, $RbJoypad))
$Form.Controls.Add($GrpMode)

# Encart Info Caracteres / Touches hypinput.ini
$GrpKeys = New-Object System.Windows.Forms.GroupBox
$GrpKeys.Text = " Controles Actifs (hypinput.ini - SDL2) "
$GrpKeys.Font = $FontUiBold
$GrpKeys.ForeColor = $ColorFedora
$GrpKeys.Location = New-Object System.Drawing.Point(520, 182)
$GrpKeys.Size = New-Object System.Drawing.Size(332, 131)

$LblKeysInfo = New-Object System.Windows.Forms.Label
$LblKeysInfo.Font = $FontMono
$LblKeysInfo.ForeColor = $ColorText
$LblKeysInfo.Location = New-Object System.Drawing.Point(12, 22)
$LblKeysInfo.Size = New-Object System.Drawing.Size(310, 102)
$LblKeysInfo.Text = @"
[5]            : Ajouter un credit
[1]            : Demarrer 1 joueur
[Gachette/G]   : Tirer (BUTTON1)
[Clic D / Alt] : Recharger (BUTTON2)
[Echap]        : Quitter le jeu
"@
$GrpKeys.Controls.Add($LblKeysInfo)
$Form.Controls.Add($GrpKeys)

# Boutons d'action & Options
$BtnLaunch = New-Object System.Windows.Forms.Button
$BtnLaunch.Text = "LANCER LE JEU"
$BtnLaunch.Font = $FontUiBold
$BtnLaunch.BackColor = $ColorFedora
$BtnLaunch.ForeColor = [System.Drawing.Color]::FromArgb(15, 20, 28)
$BtnLaunch.FlatStyle = "Flat"
$BtnLaunch.Location = New-Object System.Drawing.Point(16, 322)
$BtnLaunch.Size = New-Object System.Drawing.Size(340, 36)
$Form.Controls.Add($BtnLaunch)

$BtnRefresh = New-Object System.Windows.Forms.Button
$BtnRefresh.Text = "Actualiser"
$BtnRefresh.Font = $FontUi
$BtnRefresh.BackColor = $ColorBgPanel
$BtnRefresh.ForeColor = $ColorText
$BtnRefresh.FlatStyle = "Flat"
$BtnRefresh.Location = New-Object System.Drawing.Point(366, 322)
$BtnRefresh.Size = New-Object System.Drawing.Size(140, 36)
$Form.Controls.Add($BtnRefresh)

$ChkWindowed = New-Object System.Windows.Forms.CheckBox
$ChkWindowed.Text = "Mode fenetre (sans -fullscreen)"
$ChkWindowed.Font = $FontUi
$ChkWindowed.ForeColor = $ColorText
$ChkWindowed.Location = New-Object System.Drawing.Point(520, 326)
$ChkWindowed.Size = New-Object System.Drawing.Size(332, 28)
$Form.Controls.Add($ChkWindowed)

# Zone de Logs [EMU] en direct
$LblLog = New-Object System.Windows.Forms.Label
$LblLog.Text = "JOURNAL D'EXECUTION EN DIRECT ([sudo start-systemd])"
$LblLog.Font = $FontUiBold
$LblLog.ForeColor = $ColorFedora
$LblLog.Location = New-Object System.Drawing.Point(16, 370)
$LblLog.Size = New-Object System.Drawing.Size(480, 20)
$Form.Controls.Add($LblLog)

$TxtLog = New-Object System.Windows.Forms.TextBox
$TxtLog.Location = New-Object System.Drawing.Point(16, 392)
$TxtLog.Size = New-Object System.Drawing.Size(836, 195)
$TxtLog.Multiline = $true
$TxtLog.ScrollBars = "Vertical"
$TxtLog.ReadOnly = $true
$TxtLog.BackColor = $ColorLogBg
$TxtLog.ForeColor = $ColorText
$TxtLog.Font = $FontMono
$TxtLog.BorderStyle = "FixedSingle"
$Form.Controls.Add($TxtLog)
function Write-GuiLog {
    param ([string]$Message)
    if ($TxtLog.InvokeRequired) {
        $TxtLog.Invoke([Action[string]]{ param($m) $TxtLog.AppendText("$m`r`n"); $TxtLog.SelectionStart = $TxtLog.Text.Length; $TxtLog.ScrollToCaret() }, $Message)
    } else {
        $TxtLog.AppendText("$Message`r`n")
        $TxtLog.SelectionStart = $TxtLog.Text.Length
        $TxtLog.ScrollToCaret()
        [System.Windows.Forms.Application]::DoEvents()
    }
}

$Script:CurrentCatalog = @()
function Update-GameListUI {
    $ListGames.Items.Clear()
    $Script:CurrentCatalog = Get-GamesCatalog
    foreach ($Item in $Script:CurrentCatalog) {
        [void]$ListGames.Items.Add($Item.Display)
    }
    if ($ListGames.Items.Count -gt 0) { $ListGames.SelectedIndex = 0 }
}

Update-GameListUI
$BtnRefresh.Add_Click({
    Update-GameListUI
    Write-GuiLog "[FEDORA-REMIX] Catalogue actualise."
})

$StartGameAction = {
    if ($ListGames.SelectedIndex -lt 0) { return }
    $SelectedGame = $Script:CurrentCatalog[$ListGames.SelectedIndex]

    if (-not (Test-Path -Path $FullEmuPath -PathType Leaf)) {
        [System.Windows.Forms.MessageBox]::Show("Binaire introuvable : $FullEmuPath", "Erreur", "OK", "Error")
        return
    }

    $TxtLog.Clear()
    $BtnLaunch.Enabled = $false
    Write-GuiLog "[FEDORA-REMIX] Preparation de : $($SelectedGame.ShortName)"

    $FullRomPath = ""
    $SingeScript = ""

    if ([string]::IsNullOrWhiteSpace($SelectedGame.FilePath) -and -not [string]::IsNullOrWhiteSpace($SelectedGame.ZipPath)) {
        $ExtractTarget = Join-Path -Path $FullGamesBaseDir -ChildPath $SelectedGame.ShortName
        Write-GuiLog "[PORTABLE] Extraction de $($SelectedGame.ZipPath)..."
        Expand-Archive -Path $SelectedGame.ZipPath -DestinationPath $ExtractTarget -Force
        Update-GameListUI

        $ExtractedTxt = Get-ChildItem -Path $ExtractTarget -Recurse -File -Filter "*.txt" -ErrorAction SilentlyContinue | Where-Object { Test-IsFramefile -FilePath $_.FullName } | Select-Object -First 1
        $ExtractedSinge = Get-ChildItem -Path $ExtractTarget -Recurse -File -Filter "*.singe" -ErrorAction SilentlyContinue | Select-Object -First 1
        $FullRomPath = if ($ExtractedTxt) { $ExtractedTxt.FullName } else { $SelectedGame.FallbackTxt }
        $SingeScript = if ($ExtractedSinge) { $ExtractedSinge.FullName } else { "" }
    }
    elseif (-not [string]::IsNullOrWhiteSpace($SelectedGame.FilePath)) {
        $FullRomPath = $SelectedGame.FilePath
        $SingeScript = $SelectedGame.SingePath
    }
    else {
        Write-GuiLog "[ERREUR] Jeu manquant dans $FullGamesBaseDir"
        $BtnLaunch.Enabled = $true
        return
    }

    Repair-SingeScripts -GameDir (Split-Path -Path $FullRomPath -Parent)

    $InputMode = if ($RbLightgun.Checked) { "Lightgun" } elseif ($RbJoypad.Checked) { "Joypad" } else { "Mouse" }
    $EmuBinDir   = Split-Path -Path $FullEmuPath -Parent
    $EtcInputIni = Join-Path -Path $EtcDir -ChildPath "hypinput.ini"
    $VarInputIni = Join-Path -Path $VarDir -ChildPath "hypinput.ini"
    $BinInputIni = Join-Path -Path $EmuBinDir -ChildPath "hypinput.ini"

    $IniContent = @"
[KEYBOARD]
KEY_UP = 1073741906 114 0
KEY_DOWN = 1073741905 102 0
KEY_LEFT = 1073741904 100 0
KEY_RIGHT = 1073741903 103 0
KEY_COIN1 = 53 0 0
KEY_COIN2 = 54 0 0
KEY_START1 = 49 0 0
KEY_START2 = 50 0 0
KEY_BUTTON1 = 1073742048 97 1
KEY_BUTTON2 = 1073742050 115 2
KEY_BUTTON3 = 32 113 3
KEY_SKILL1 = $(if ($InputMode -eq 'Joypad') { '119' } else { '1073742049 119' }) 0
KEY_SKILL2 = 122 105 0
KEY_SKILL3 = 120 107 0
KEY_SERVICE = 57 0 0
KEY_TEST = 1073741883 0 0
KEY_RESET = 1073741884 0 0
KEY_SCREENSHOT = 1073741893 0 0
KEY_QUIT = 27 0 0
KEY_PAUSE = 112 0 0
KEY_CONSOLE = 92 0 0
KEY_TILT = 116 0 0
"@
    Set-Content -Path $EtcInputIni -Value $IniContent -Encoding ASCII -Force
    Copy-Item -Path $EtcInputIni -Destination $VarInputIni -Force
    Copy-Item -Path $EtcInputIni -Destination $BinInputIni -Force

    $XpadderStarted = $false
    if (($InputMode -eq "Joypad") -and (Test-Path -Path $FullXpadderExe -PathType Leaf)) {
        Write-GuiLog "[FEDORA-REMIX] Chargement profil Xpadder..."
        Start-Process -FilePath $FullXpadderExe -ArgumentList "`"$FullXpadderProfile`" /M" -WorkingDirectory (Split-Path -Path $FullXpadderExe -Parent)
        $XpadderStarted = $true
        Start-Sleep -Milliseconds 500
    }

    # Jonction NTFS portable
    $BinSingeLink = Join-Path -Path $EmuBinDir -ChildPath "singe"
    $NeedJunction = $true
    if (Test-Path -Path $BinSingeLink) {
        $LinkItem = Get-Item -Path $BinSingeLink -Force
        if ($LinkItem.LinkType -eq "Junction" -and ($LinkItem.Target -contains $FullGamesBaseDir)) { $NeedJunction = $false }
        else { cmd /c rmdir "`"$BinSingeLink`"" 2>$null }
    }
    if ($NeedJunction) {
        Write-GuiLog "[PORTABLE] Jonction Singe -> $FullGamesBaseDir"
        New-Item -ItemType Junction -Path $BinSingeLink -Target $FullGamesBaseDir -Force | Out-Null
    }

    $RawArgs = @("singe", "vldp", "-framefile", $FullRomPath)
    if (-not [string]::IsNullOrWhiteSpace($SingeScript)) { $RawArgs += @("-script", $SingeScript) }
    $RawArgs += @("-homedir", $VarDir, "-datadir", $EmuBinDir, "-keymapfile", "hypinput.ini")

    if ($InputMode -in "Lightgun", "Mouse") { $RawArgs += "-manymouse" }
    if ($InputMode -eq "Lightgun") { $RawArgs += "-nocrosshair" }

    $ActiveExtra = if ($ChkWindowed.Checked) { ($ExtraArgs -replace '-fullscreen', '').Trim() } else { $ExtraArgs }
    if (-not [string]::IsNullOrWhiteSpace($ActiveExtra)) {
        $RawArgs += ($ActiveExtra -split '\s+' | Where-Object { $_ -ne "" })
    }

    Write-GuiLog "[EXEC] $FullEmuPath $($RawArgs -join ' ')"

    $VarLogFile = Join-Path -Path $VarDir -ChildPath "hypseus.log"
    $BinLogFile = Join-Path -Path $EmuBinDir -ChildPath "hypseus.log"
    foreach ($L in @($VarLogFile, $BinLogFile)) { if (Test-Path -Path $L) { Remove-Item -Path $L -Force -ErrorAction SilentlyContinue } }

    # Execution asynchrone sans deadlock
    $Psi = New-Object System.Diagnostics.ProcessStartInfo
    $Psi.FileName = $FullEmuPath
    $Psi.Arguments = ($RawArgs | ForEach-Object { if ($_ -match '\s') { "`"$_`"" } else { $_ } }) -join ' '
    $Psi.WorkingDirectory = $EmuBinDir
    $Psi.UseShellExecute = $false
    $Psi.RedirectStandardOutput = $true
    $Psi.RedirectStandardError = $true
    $Psi.CreateNoWindow = $true

    $Proc = New-Object System.Diagnostics.Process
    $Proc.StartInfo = $Psi

    [void]$Proc.Start()
    $OutTask = $Proc.StandardOutput.ReadLineAsync()
    $ErrTask = $Proc.StandardError.ReadLineAsync()

    while (-not $Proc.HasExited) {
        if ($OutTask.IsCompleted) {
            if ($null -ne $OutTask.Result) { Write-GuiLog "  [EMU] $($OutTask.Result)" }
            if (-not $Proc.StandardOutput.EndOfStream) { $OutTask = $Proc.StandardOutput.ReadLineAsync() }
        }
        if ($ErrTask.IsCompleted) {
            if ($null -ne $ErrTask.Result) { Write-GuiLog "  [ERR] $($ErrTask.Result)" }
            if (-not $Proc.StandardError.EndOfStream) { $ErrTask = $Proc.StandardError.ReadLineAsync() }
        }
        [System.Windows.Forms.Application]::DoEvents()
        Start-Sleep -Milliseconds 20
    }

    while (-not $Proc.StandardOutput.EndOfStream) { Write-GuiLog "  [EMU] $($Proc.StandardOutput.ReadLine())" }
    while (-not $Proc.StandardError.EndOfStream)  { Write-GuiLog "  [ERR] $($Proc.StandardError.ReadLine())" }

    $ActiveLog = @($VarLogFile, $BinLogFile) | Where-Object { Test-Path -Path $_ -PathType Leaf } | Select-Object -First 1
    if ($ActiveLog) { Move-Item -Path $ActiveLog -Destination (Join-Path -Path $LogDir -ChildPath "hypseus.log") -Force }

    Write-GuiLog "[INFO] Processus termine (Code : $($Proc.ExitCode))"

    if ($XpadderStarted -and (Test-Path -Path $FullXpadderExe -PathType Leaf)) {
        Start-Process -FilePath $FullXpadderExe -ArgumentList "/C" -WorkingDirectory (Split-Path -Path $FullXpadderExe -Parent)
    }
    $BtnLaunch.Enabled = $true
}

$BtnLaunch.Add_Click($StartGameAction)
$ListGames.Add_DoubleClick($StartGameAction)

Write-GuiLog "[FEDORA-REMIX] Interface prete. Selectionnez un jeu ou double-cliquez pour demarrer."
[void]$Form.ShowDialog()

# Liberation memoire image
$Bmp.Dispose()
$MemStream.Dispose()
