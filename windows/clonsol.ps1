<#
.SYNOPSIS
  Build, test and run clonsol on Windows, where there is no Nix.

.DESCRIPTION
  windows/clonsol.ps1 setup     Fetch SDL3, raclette, JetBrains Mono and a pinned Quicklisp
                                into .windows/, and compile the Lisp dependencies.
  windows/clonsol.ps1 test      Run the FiveAM unit tests.
  windows/clonsol.ps1 dev       The development image with Slynk (CLONSOL_SLYNK_PORT, default 4005).
  windows/clonsol.ps1 run ARGS  Run clonsol:main from source, e.g. run --version.
  windows/clonsol.ps1 build [LANGUAGE]
                                Save the executable .\clonsol.exe, which starts in LANGUAGE:
                                no (Norwegian, the default) or en (English).
  windows/clonsol.ps1 package [LANGUAGE]
                                Build, then put clonsol.exe with SDL3.dll, fonts, example carts,
                                guides and LISENSER.txt (LICENCES.txt in English; the licences of
                                all it holds) in dist\clonsol-windows-x64-LANGUAGE\ and zip it.
                                Both languages if none is given.

  Needs only SBCL on PATH. The other commands run setup first when it has not
  been done, or when flake.lock names another raclette than the one fetched.
#>
param(
  [Parameter(Position = 0)]
  [ValidateSet('setup', 'test', 'dev', 'run', 'build', 'package')]
  [string]$Command = 'run',
  [Parameter(Position = 1, ValueFromRemainingArguments = $true)]
  [string[]]$Rest = @()
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$Root = Split-Path -Parent $PSScriptRoot
$Local = Join-Path $Root '.windows'
$Bin = Join-Path $Local 'bin'
$Fonts = Join-Path $Local 'fonts'
$Downloads = Join-Path $Local 'downloads'
$Init = Join-Path $PSScriptRoot 'init.lisp'

# Pinned versions of what setup fetches.
$SdlVersion = '3.4.18'
$FontVersion = '2.304'
$QuicklispDist = 'http://beta.quicklisp.org/dist/quicklisp/2026-01-01/distinfo.txt'

# raclette is the one flake.lock names, so that Nix and this build agree.
$RacletteRev = (Get-Content -Raw (Join-Path $Root 'flake.lock') | ConvertFrom-Json).nodes.raclette.locked.rev
$LocalProjects = Join-Path $Local 'quicklisp\local-projects'
$Raclette = Join-Path $LocalProjects "raclette-$RacletteRev"

# SDL3.dll is found on PATH, and beside clonsol.exe in the package.
$env:PATH = "$Bin;$env:PATH"
$env:CLONSOL_FONT_DIR = $Fonts

function Invoke-Sbcl {
  param([string[]]$Arguments)
  & sbcl --noinform --no-userinit --load $Init @Arguments
  if ($LASTEXITCODE -ne 0) { throw "sbcl exited with $LASTEXITCODE" }
}

function Get-Download {
  param([string]$Url, [string]$Name)
  $path = Join-Path $Downloads $Name
  if (-not (Test-Path $path)) {
    Write-Host "Fetching $Url"
    # SourceForge sends a browser a page that picks a mirror, and curl the file.
    Invoke-WebRequest -Uri $Url -OutFile "$path.part" -UserAgent 'curl'
    Move-Item "$path.part" $path
  }
  $path
}

function Expand-Into {
  param([string]$Zip, [string]$Name)
  $dir = Join-Path $Downloads $Name
  if (-not (Test-Path $dir)) { Expand-Archive -Path $Zip -DestinationPath $dir }
  $dir
}

function Invoke-Setup {
  if (-not (Get-Command sbcl -ErrorAction SilentlyContinue)) { throw 'SBCL is not on PATH.' }
  New-Item -ItemType Directory -Force $Bin, $Fonts, $Downloads | Out-Null

  $sdl = Get-Download "https://github.com/libsdl-org/SDL/releases/download/release-$SdlVersion/SDL3-$SdlVersion-win32-x64.zip" "SDL3-$SdlVersion-win32-x64.zip"
  Copy-Item (Join-Path (Expand-Into $sdl "SDL3-$SdlVersion") 'SDL3.dll') $Bin

  $font = Get-Download "https://github.com/JetBrains/JetBrainsMono/releases/download/v$FontVersion/JetBrainsMono-$FontVersion.zip" "JetBrainsMono-$FontVersion.zip"
  $fontDir = Expand-Into $font "JetBrainsMono-$FontVersion"
  Copy-Item (Join-Path $fontDir 'fonts\ttf\JetBrainsMono-Regular.ttf'), (Join-Path $fontDir 'fonts\ttf\JetBrainsMono-Bold.ttf'), (Join-Path $fontDir 'OFL.txt') $Fonts

  $quicklisp = Join-Path $Local 'quicklisp'
  if (-not (Test-Path (Join-Path $quicklisp 'setup.lisp'))) {
    $installer = Get-Download 'http://beta.quicklisp.org/quicklisp.lisp' 'quicklisp.lisp'
    $target = ($quicklisp -replace '\\', '/') + '/'
    & sbcl --noinform --no-userinit --non-interactive --load $installer `
      --eval "(quicklisp-quickstart:install :path `"$target`" :dist-url `"$QuicklispDist`")"
    if ($LASTEXITCODE -ne 0) { throw 'Installing Quicklisp failed.' }
  }

  # Quicklisp finds a library that is not in its dist here.
  if (-not (Test-Path $Raclette)) {
    $archive = Get-Download "https://github.com/ToreAad/raclette/archive/$RacletteRev.zip" "raclette-$RacletteRev.zip"
    Get-ChildItem $LocalProjects -Filter 'raclette-*' | Remove-Item -Recurse -Force
    Expand-Archive -Path $archive -DestinationPath $LocalProjects
  }

  # Fetch and compile every dependency, and clonsol, once.
  Invoke-Sbcl @('--non-interactive', '--eval', '(ql:quickload (list "clonsol" "clonsol/tests"))')
}

# Without this, a build after flake.lock changed would use the old raclette.
function Confirm-Setup {
  $needed = @($Raclette, (Join-Path $Local 'quicklisp\setup.lisp'), (Join-Path $Bin 'SDL3.dll'),
              (Join-Path $Fonts 'JetBrainsMono-Regular.ttf'))
  if ($needed | Where-Object { -not (Test-Path $_) }) { Invoke-Setup }
}

# What the package has in each language: the guides, the example carts and the
# name of the file with the licences.
$Languages = [ordered]@{
  no = @{ Guides = @('docs\brukerveiledning.md', 'docs\funksjoner.md', 'docs\musikk.md',
                    'docs\kom-i-gang-med-clonsol.html')
          Carts = 'carts'; Licences = 'LISENSER.txt' }
  en = @{ Guides = @('docs\en\user-guide.md', 'docs\en\functions.md', 'docs\en\music.md',
                    'docs\en\getting-started-with-clonsol.html')
          Carts = 'carts-en'; Licences = 'LICENCES.txt' }
}

# The languages asked for on the command line, or $Default.
function Get-Languages {
  param([string[]]$Default)
  $asked = @(if ($Rest.Count) { $Rest } else { $Default })
  foreach ($language in $asked) {
    if (-not $Languages.Contains($language)) { throw "clonsol has the languages no and en, not $language." }
  }
  $asked
}

function Invoke-Build {
  param([string]$Language)
  $before = $env:CLONSOL_LANGUAGE
  $env:CLONSOL_LANGUAGE = $Language
  Push-Location $Root
  try { Invoke-Sbcl @('--non-interactive', '--load', 'build.lisp') } finally {
    Pop-Location
    $env:CLONSOL_LANGUAGE = $before
  }
}

# The licences of what the zip holds besides clonsol's own Lisp, one file each
# in .windows\licenses\: those of SBCL and SDL from their source releases, of
# the fonts and of the Quicklisp client; scripts/licenses.lisp adds them and
# the Lisp libraries' licences to the package's licence file.
function Get-NativeLicenses {
  $dir = Join-Path $Local 'licenses'
  $sources = Join-Path $Local 'licence-sources'
  foreach ($d in @($dir, $sources)) { if (Test-Path $d) { Remove-Item -Recurse -Force $d } }
  New-Item -ItemType Directory -Force $dir, $sources | Out-Null
  # Windows' own bsdtar, not an MSYS2 or Git tar that reads C: as a host name.
  $tar = Join-Path $env:SystemRoot 'System32\tar.exe'
  $sbclVersion = ((& sbcl --version) -split ' ')[1]
  $archives = @(
    @{ Url = "https://downloads.sourceforge.net/project/sbcl/sbcl/$sbclVersion/sbcl-$sbclVersion-source.tar.bz2"
       Files = @("sbcl-$sbclVersion/COPYING") },
    @{ Url = "https://github.com/libsdl-org/SDL/releases/download/release-$SdlVersion/SDL3-$SdlVersion.tar.gz"
       Files = @("SDL3-$SdlVersion/LICENSE.txt") })
  foreach ($archive in $archives) {
    $path = Get-Download $archive.Url ($archive.Url -split '/')[-1]
    & $tar -xf $path -C $sources @($archive.Files)
    if ($LASTEXITCODE -ne 0) { throw "Could not unpack the licences from $path." }
  }
  Copy-Item (Join-Path $sources "sbcl-$sbclVersion\COPYING") (Join-Path $dir "SBCL $sbclVersion.txt")
  Copy-Item (Join-Path $sources "SDL3-$SdlVersion\LICENSE.txt") (Join-Path $dir "SDL3 $SdlVersion.txt")
  Copy-Item (Join-Path $Raclette 'assets\OFL.txt') (Join-Path $dir 'Inter and JetBrains Mono (in raclette).txt')
  Copy-Item (Join-Path $Fonts 'OFL.txt') (Join-Path $dir "JetBrains Mono $FontVersion.txt")

  # The Quicklisp client is in the image too: init.lisp loads it.
  $qlVersion = (Get-Content (Join-Path $Local 'quicklisp\quicklisp\version.txt')).Trim()
  $qlLicence = Get-Download "https://raw.githubusercontent.com/quicklisp/quicklisp-client/version-$qlVersion/LICENSE.txt" "quicklisp-client-$qlVersion-LICENSE.txt"
  Copy-Item $qlLicence (Join-Path $dir "Quicklisp client $qlVersion.txt")
  $dir
}

function Invoke-Package {
  param([string]$Language)
  $parts = $Languages[$Language]
  Invoke-Build $Language
  $version = [regex]::Match((Get-Content (Join-Path $Root 'clonsol.asd') -Raw), ':version "([^"]+)"').Groups[1].Value
  $dist = Join-Path $Root 'dist'
  $out = Join-Path $dist "clonsol-windows-x64-$Language"
  if (Test-Path $out) { Remove-Item -Recurse -Force $out }
  New-Item -ItemType Directory -Force $out, (Join-Path $out 'docs') | Out-Null

  Copy-Item (Join-Path $Root 'clonsol.exe') $out
  Copy-Item (Join-Path $Bin 'SDL3.dll') $out
  Copy-Item -Recurse $Fonts (Join-Path $out 'fonts')
  Copy-Item -Recurse (Join-Path $Root $parts.Carts) (Join-Path $out 'carts')
  foreach ($doc in $parts.Guides) {
    Copy-Item (Join-Path $Root $doc) (Join-Path $out 'docs')
  }
  $licences = ((Get-NativeLicenses) -replace '\\', '/') + '/'
  $target = (Join-Path $out $parts.Licences) -replace '\\', '/'
  $script = (Join-Path $Root 'scripts\licenses.lisp') -replace '\\', '/'
  Invoke-Sbcl @('--non-interactive', '--eval', '(asdf:load-system "clonsol")', '--load', $script,
                '--eval', "(write-licenses `"$target`" `"$licences`" :$Language)")

  $zip = Join-Path $dist "clonsol-$version-windows-x64-$Language.zip"
  if (Test-Path $zip) { Remove-Item $zip }
  Compress-Archive -Path $out -DestinationPath $zip
  Write-Host "Wrote $zip"
}

if ($Command -ne 'setup') { Confirm-Setup }

switch ($Command) {
  'setup' { Invoke-Setup }
  'test' {
    Push-Location $Root
    try { Invoke-Sbcl @('--non-interactive', '--load', 'test.lisp') } finally { Pop-Location }
  }
  'dev' {
    Push-Location $Root
    try { Invoke-Sbcl @('--load', 'dev.lisp') } finally { Pop-Location }
  }
  'run' {
    $quoted = ($Rest | ForEach-Object { '"' + ($_ -replace '\\', '\\' -replace '"', '\"') + '"' }) -join ' '
    Invoke-Sbcl @('--non-interactive', '--eval', '(asdf:load-system "clonsol")',
                  '--eval', "(sb-ext:exit :code (clonsol:main (list $quoted)))")
  }
  'build' { Invoke-Build @(Get-Languages 'no')[0] }
  'package' { foreach ($language in @(Get-Languages 'no', 'en')) { Invoke-Package $language } }
}
