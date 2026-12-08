# Keeps the abseil and zlib that V8 is built with from clashing with other
# copies of them in a program that links v8_monolith.lib. Dawn has abseil, and
# Skia has zlib under the same names as V8's.
#
# v8_deconflict.sh does this for the Unix libraries after the build, by making
# the symbols local. The objects of a Windows library cannot be changed that
# way, so it is done before the build. args/Windows.gn builds V8 without zlib
# (v8_use_zlib=false), and
#
#   v8_deconflict.ps1 apply <v8 folder>
#
# puts V8's abseil in a namespace of its own, which becomes part of the name
# of every symbol it defines. After the build,
#
#   v8_deconflict.ps1 check <v8_monolith.lib>
#
# fails if the library defines an abseil symbol without the namespace, or any
# of zlib's.

param(
  [Parameter(Mandatory = $true)][ValidateSet('apply', 'check')][string]$Mode,
  [Parameter(Mandatory = $true)][string]$Path
)

$ErrorActionPreference = 'Stop'

$abslNamespace = 'v8_monolith'

function Edit-Source([string]$file, [string]$old, [string]$new) {
  if (-not (Test-Path $file)) {
    throw "v8_deconflict: $file not found"
  }

  $text = [System.IO.File]::ReadAllText($file)
  if (-not $text.Contains($old)) {
    if ($text.Contains($new)) {
      return
    }
    throw "v8_deconflict: '$old' not found in $file"
  }

  $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
  [System.IO.File]::WriteAllText($file, $text.Replace($old, $new), $utf8NoBom)
  Write-Host "v8_deconflict: changed $file"
}

if ($Mode -eq 'apply') {
  $options = Join-Path $Path 'third_party\abseil-cpp\absl\base\options.h'
  Edit-Source $options '#define ABSL_OPTION_USE_INLINE_NAMESPACE 0' '#define ABSL_OPTION_USE_INLINE_NAMESPACE 1'
  Edit-Source $options '#define ABSL_OPTION_INLINE_NAMESPACE_NAME head' "#define ABSL_OPTION_INLINE_NAMESPACE_NAME $abslNamespace"
  exit 0
}

if (-not (Test-Path $Path)) {
  throw "v8_deconflict: $Path not found"
}

$nm = $null
$candidates = @()
if ($Env:V8_CLANG_BASE_PATH) {
  $candidates += (Join-Path $Env:V8_CLANG_BASE_PATH 'bin\llvm-nm.exe')
}
$onPath = Get-Command llvm-nm.exe -ErrorAction SilentlyContinue
if ($onPath) {
  $candidates += $onPath.Source
}
$candidates += 'C:\Program Files\LLVM\bin\llvm-nm.exe'

foreach ($candidate in $candidates) {
  if (Test-Path $candidate) {
    $nm = $candidate
    break
  }
}

if (-not $nm) {
  throw "v8_deconflict: llvm-nm not found (looked for $($candidates -join ', '))"
}

# The symbols the library defines for others to link to, one a line with the
# name last
$listing = [System.IO.Path]::GetTempFileName()
$errors = [System.IO.Path]::GetTempFileName()

$process = Start-Process -FilePath $nm -ArgumentList @('--defined-only', '--extern-only', "`"$Path`"") `
  -RedirectStandardOutput $listing -RedirectStandardError $errors -NoNewWindow -Wait -PassThru

if ($process.ExitCode -ne 0) {
  Get-Content $errors -TotalCount 20 | ForEach-Object { Write-Host "  $_" }
  throw "v8_deconflict: $nm failed ($($process.ExitCode))"
}

$total = 0
$abseil = 0
$missed = New-Object System.Collections.Generic.List[string]

foreach ($line in [System.IO.File]::ReadLines($listing)) {
  $space = $line.LastIndexOf(' ')
  if ($space -lt 0) {
    continue
  }

  $symbol = $line.Substring($space + 1)
  $total++

  if ($symbol.Contains('@absl@@')) {
    # A C++ name of abseil's, or one that has an abseil type in it
    if ($symbol.Contains("$abslNamespace@absl@@")) {
      $abseil++
    } else {
      $missed.Add($symbol)
    }
  } elseif ($symbol.StartsWith('AbslInternal')) {
    # abseil's C functions have the namespace at the end
    if ($symbol.EndsWith("_$abslNamespace")) {
      $abseil++
    } else {
      $missed.Add($symbol)
    }
  } elseif ($symbol.StartsWith('Cr_z_')) {
    $missed.Add($symbol)
  }
}

Remove-Item $listing, $errors -ErrorAction SilentlyContinue

Write-Host "v8_deconflict: $total symbols defined, $abseil with abseil's namespace ($abslNamespace)"

if ($missed.Count -gt 0) {
  $missed | Select-Object -Unique -First 20 | ForEach-Object { Write-Host "  $_" }
  throw "v8_deconflict: $($missed.Count) abseil or zlib symbols would clash with another copy"
}

if ($abseil -eq 0) {
  throw "v8_deconflict: found no abseil symbols at all, so the listing is not what was expected"
}

Write-Host "OK: no abseil or zlib symbols that clash"
