<#
.SYNOPSIS
  Build, test and run clonsol on Windows, where there is no Nix.

.DESCRIPTION
  windows/clonsol.ps1 setup     Fetch SDL2, SDL2_ttf, JetBrains Mono and a pinned Quicklisp
                                into .windows/, and compile the Lisp dependencies.
  windows/clonsol.ps1 test      Run the FiveAM unit tests.
  windows/clonsol.ps1 dev       The development image with Slynk (CLONSOL_SLYNK_PORT, default 4005).
  windows/clonsol.ps1 run ARGS  Run clonsol:main from source, e.g. run --version.
  windows/clonsol.ps1 build     Save the executable .\clonsol.exe.
  windows/clonsol.ps1 package   Build, then put clonsol.exe with its DLLs, fonts, example carts,
                                guides and LISENSER.txt (the licences of all it holds) in
                                dist\clonsol-windows-x64\ and zip it.

  Needs SBCL on PATH and MSYS2 (MSYS2_ROOT, default C:\msys64) with the
  mingw-w64-x86_64-gcc and mingw-w64-x86_64-libffi packages: cffi-libffi,
  which sdl2-ttf uses, compiles a small C program when it is first built,
  and its libffi-8.dll is shipped with clonsol.exe.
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
$Msys = if ($env:MSYS2_ROOT) { $env:MSYS2_ROOT } else { 'C:\msys64' }
$Mingw = Join-Path $Msys 'mingw64\bin'

# Pinned versions of what setup fetches.
$SdlVersion = '2.32.10'
$SdlTtfVersion = '2.24.0'
$FontVersion = '2.304'
$QuicklispDist = 'http://beta.quicklisp.org/dist/quicklisp/2026-01-01/distinfo.txt'

# The DLLs clonsol.exe opens: SDL2 and SDL2_ttf, and libffi for cffi-libffi.
$Dlls = @('SDL2.dll', 'SDL2_ttf.dll', 'libffi-8.dll')

# SDL2 and libffi are found on PATH; gcc too, when cffi-libffi is built.
$env:PATH = "$Bin;$Mingw;$env:PATH"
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
  foreach ($file in @('gcc.exe', 'libffi-8.dll')) {
    if (-not (Test-Path (Join-Path $Mingw $file))) {
      throw "$file is not in $Mingw; install MSYS2 and run: pacman -S mingw-w64-x86_64-gcc mingw-w64-x86_64-libffi"
    }
  }
  New-Item -ItemType Directory -Force $Bin, $Fonts, $Downloads | Out-Null

  $sdl = Get-Download "https://github.com/libsdl-org/SDL/releases/download/release-$SdlVersion/SDL2-$SdlVersion-win32-x64.zip" "SDL2-$SdlVersion.zip"
  Copy-Item (Join-Path (Expand-Into $sdl "SDL2-$SdlVersion") 'SDL2.dll') $Bin
  $ttf = Get-Download "https://github.com/libsdl-org/SDL_ttf/releases/download/release-$SdlTtfVersion/SDL2_ttf-$SdlTtfVersion-win32-x64.zip" "SDL2_ttf-$SdlTtfVersion.zip"
  Copy-Item (Join-Path (Expand-Into $ttf "SDL2_ttf-$SdlTtfVersion") 'SDL2_ttf.dll') $Bin
  Copy-Item (Join-Path $Mingw 'libffi-8.dll') $Bin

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

  # Fetch and compile every dependency, and clonsol, once.
  Invoke-Sbcl @('--non-interactive', '--eval', '(ql:quickload (list "clonsol" "clonsol/tests"))')
}

function Invoke-Build {
  Push-Location $Root
  try { Invoke-Sbcl @('--non-interactive', '--load', 'build.lisp') } finally { Pop-Location }
}

# The licences of what the zip holds besides clonsol's own Lisp, one file each
# in .windows\licenses\, taken from the source releases the DLLs were built
# from (SDL2_ttf.dll holds FreeType and HarfBuzz), MSYS2's libffi, the font,
# SBCL and the Quicklisp client; scripts/licenses.lisp adds them and the
# Lisp libraries' licences to LISENSER.txt.
function Get-NativeLicenses {
  $dir = Join-Path $Local 'licenses'
  $sources = Join-Path $Local 'licence-sources'
  foreach ($d in @($dir, $sources)) { if (Test-Path $d) { Remove-Item -Recurse -Force $d } }
  New-Item -ItemType Directory -Force $dir, $sources | Out-Null
  # Windows' own bsdtar, not an MSYS2 or Git tar that reads C: as a host name.
  $tar = Join-Path $env:SystemRoot 'System32\tar.exe'
  $sbclVersion = ((& sbcl --version) -split ' ')[1]
  $ttf = "SDL2_ttf-$SdlTtfVersion"
  $freetype = Join-Path $sources "$ttf\external\freetype"
  $archives = @(
    @{ Url = "https://downloads.sourceforge.net/project/sbcl/sbcl/$sbclVersion/sbcl-$sbclVersion-source.tar.bz2"
       Files = @("sbcl-$sbclVersion/COPYING") },
    @{ Url = "https://github.com/libsdl-org/SDL/releases/download/release-$SdlVersion/SDL2-$SdlVersion.tar.gz"
       Files = @("SDL2-$SdlVersion/LICENSE.txt") },
    @{ Url = "https://github.com/libsdl-org/SDL_ttf/releases/download/release-$SdlTtfVersion/$ttf.tar.gz"
       Files = @("$ttf/LICENSE.txt", "$ttf/external/harfbuzz/COPYING", "$ttf/external/freetype/LICENSE.TXT",
                 "$ttf/external/freetype/docs/FTL.TXT", "$ttf/external/freetype/src/bdf/README",
                 "$ttf/external/freetype/src/pcf/README", "$ttf/external/freetype/include/freetype/freetype.h") })
  foreach ($archive in $archives) {
    $path = Get-Download $archive.Url ($archive.Url -split '/')[-1]
    & $tar -xf $path -C $sources @($archive.Files)
    if ($LASTEXITCODE -ne 0) { throw "Could not unpack the licences from $path." }
  }
  Copy-Item (Join-Path $sources "sbcl-$sbclVersion\COPYING") (Join-Path $dir "SBCL $sbclVersion.txt")
  Copy-Item (Join-Path $sources "SDL2-$SdlVersion\LICENSE.txt") (Join-Path $dir "SDL2 $SdlVersion.txt")
  Copy-Item (Join-Path $sources "$ttf\LICENSE.txt") (Join-Path $dir "SDL2_ttf $SdlTtfVersion.txt")
  Copy-Item (Join-Path $sources "$ttf\external\harfbuzz\COPYING") (Join-Path $dir 'HarfBuzz (in SDL2_ttf).txt')
  Copy-Item (Join-Path $Msys 'mingw64\share\licenses\libffi\LICENSE') (Join-Path $dir 'libffi.txt')
  Copy-Item (Join-Path $Fonts 'OFL.txt') (Join-Path $dir "JetBrains Mono $FontVersion.txt")

  # FreeType's licence asks for this credit, with the year of its version.
  $header = Get-Content -Raw (Join-Path $freetype 'include\freetype\freetype.h')
  $year = [regex]::Match($header, 'Copyright \(C\) 1996-(\d{4})').Groups[1].Value
  $notice = "Portions of this software are copyright $([char]0xA9) $year The FreeType Project (www.freetype.org).`nAll rights reserved.`n"
  foreach ($file in @('LICENSE.TXT', 'docs/FTL.TXT', 'src/bdf/README', 'src/pcf/README')) {
    $notice += "`n--- $file`n`n" + (Get-Content -Raw (Join-Path $freetype $file))
  }
  [IO.File]::WriteAllText((Join-Path $dir 'FreeType (in SDL2_ttf).txt'), $notice)

  # The Quicklisp client is in the image too: init.lisp loads it.
  $qlVersion = (Get-Content (Join-Path $Local 'quicklisp\quicklisp\version.txt')).Trim()
  $qlLicence = Get-Download "https://raw.githubusercontent.com/quicklisp/quicklisp-client/version-$qlVersion/LICENSE.txt" "quicklisp-client-$qlVersion-LICENSE.txt"
  Copy-Item $qlLicence (Join-Path $dir "Quicklisp client $qlVersion.txt")
  $dir
}

function Invoke-Package {
  Invoke-Build
  $version = [regex]::Match((Get-Content (Join-Path $Root 'clonsol.asd') -Raw), ':version "([^"]+)"').Groups[1].Value
  $dist = Join-Path $Root 'dist'
  $out = Join-Path $dist 'clonsol-windows-x64'
  if (Test-Path $out) { Remove-Item -Recurse -Force $out }
  New-Item -ItemType Directory -Force $out, (Join-Path $out 'docs') | Out-Null

  Copy-Item (Join-Path $Root 'clonsol.exe') $out
  foreach ($dll in $Dlls) { Copy-Item (Join-Path $Bin $dll) $out }
  Copy-Item -Recurse $Fonts (Join-Path $out 'fonts')
  Copy-Item -Recurse (Join-Path $Root 'carts') (Join-Path $out 'carts')
  foreach ($doc in @('brukerveiledning.md', 'funksjoner.md', 'musikk.md')) {
    Copy-Item (Join-Path $Root "docs\$doc") (Join-Path $out 'docs')
  }
  $licences = ((Get-NativeLicenses) -replace '\\', '/') + '/'
  $target = (Join-Path $out 'LISENSER.txt') -replace '\\', '/'
  $script = (Join-Path $Root 'scripts\licenses.lisp') -replace '\\', '/'
  Invoke-Sbcl @('--non-interactive', '--eval', '(asdf:load-system "clonsol")', '--load', $script,
                '--eval', "(write-licenses `"$target`" `"$licences`")")

  $zip = Join-Path $dist "clonsol-$version-windows-x64.zip"
  if (Test-Path $zip) { Remove-Item $zip }
  Compress-Archive -Path $out -DestinationPath $zip
  Write-Host "Wrote $zip"
}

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
  'build' { Invoke-Build }
  'package' { Invoke-Package }
}
