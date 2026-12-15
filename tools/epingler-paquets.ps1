<#
.SYNOPSIS
  Épingle les deux paquets unistream_packages sur un commit, lock compris, sans chemin local.

.DESCRIPTION
  À lancer depuis n'importe où, une fois le commit des paquets poussé sur GitHub.
  1. remplace les deux « ref: » du pubspec.yaml ;
  2. met pubspec_overrides.yaml de côté et refait le lock depuis GitHub ;
  3. vérifie le lock (deux resolved-ref sur le commit, aucun chemin local) ;
  4. commite pubspec.yaml et pubspec.lock (et pousse avec -Pousser) ;
  5. remet l'environnement local : overrides, lock en « path », skip-worktree.
  L'étape 5 a lieu même en cas d'erreur.

.EXAMPLE
  .\tools\epingler-paquets.ps1 bd05c17
  .\tools\epingler-paquets.ps1 bd05c17 -Pousser
#>
param(
  [Parameter(Mandatory = $true)][ValidatePattern('^[0-9a-f]{7,40}$')][string]$Hash,
  [switch]$Pousser
)

$ErrorActionPreference = 'Stop'
$racine = Split-Path -Parent $PSScriptRoot
Set-Location $racine
$utf8 = New-Object System.Text.UTF8Encoding($false) # sans BOM : pubspec.yaml reste tel quel

function Etape($texte) { Write-Host "`n== $texte" -ForegroundColor Cyan }
function Echec($texte) { throw "[epingler-paquets] $texte" }

# Rien d'autre en cours : le commit ne doit contenir que l'épinglage.
$sale = git status --porcelain --untracked-files=no
if ($sale) { Echec "modifications en cours, à commiter ou à mettre de côté d'abord :`n$sale" }

$overrides = Join-Path $racine 'pubspec_overrides.yaml'
$overridesOff = "$overrides.off"
$avaitOverrides = Test-Path $overrides

try {
  Etape "1. ref: -> $Hash dans pubspec.yaml"
  $pubspec = Join-Path $racine 'pubspec.yaml'
  $texte = [IO.File]::ReadAllText($pubspec)
  $motif = '(unistream_packages\.git\s*\r?\n\s*path:[^\r\n]*\r?\n\s*ref:\s*)[0-9a-f]{7,40}'
  $n = ([regex]::Matches($texte, $motif)).Count
  if ($n -ne 2) { Echec "2 « ref: » unistream_packages attendus dans pubspec.yaml, $n trouvé(s)" }
  $texte = [regex]::Replace($texte, $motif, "`${1}$Hash")
  [IO.File]::WriteAllText($pubspec, $texte, $utf8)

  Etape "2. lock refait depuis GitHub (overrides mis de côté)"
  git update-index --no-skip-worktree pubspec.lock
  if ($avaitOverrides) { Move-Item $overrides $overridesOff -Force }
  flutter pub get
  if ($LASTEXITCODE -ne 0) { Echec "flutter pub get a échoué (commit $Hash poussé sur GitHub ?)" }

  Etape "3. vérification du lock"
  $lock = [IO.File]::ReadAllText((Join-Path $racine 'pubspec.lock'))
  $refs = [regex]::Matches($lock, 'resolved-ref:\s*"?([0-9a-f]{40})') | ForEach-Object { $_.Groups[1].Value }
  $bons = @($refs | Where-Object { $_.StartsWith($Hash) })
  if ($bons.Count -ne 2) { Echec "2 resolved-ref en $Hash attendus dans le lock, $($bons.Count) trouvé(s) : $($refs -join ', ')" }
  if ($lock -match 'unistream_packages\\\\packages') { Echec "chemin local encore présent dans le lock" }
  Write-Host "lock correct : $($bons[0])" -ForegroundColor Green

  Etape "4. commit"
  git add pubspec.yaml pubspec.lock
  git commit -m "Paquets unistream_packages épinglés sur $Hash (lock compris)"
  if ($LASTEXITCODE -ne 0) { Echec "git commit a échoué" }
  if ($Pousser) {
    git push
    if ($LASTEXITCODE -ne 0) { Echec "git push a échoué" }
  }
  git show HEAD:pubspec.lock | Select-String 'resolved-ref'
}
finally {
  Etape "5. environnement local remis (overrides, lock en « path », skip-worktree)"
  if ($avaitOverrides -and (Test-Path $overridesOff)) { Move-Item $overridesOff $overrides -Force }
  if ($avaitOverrides) { flutter pub get | Out-Null }
  git update-index --skip-worktree pubspec.lock
  git status --short --untracked-files=no
}
