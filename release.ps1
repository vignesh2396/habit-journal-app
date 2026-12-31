param(
    [Parameter(Position = 0)]
    [string]$Message = '',
    [ValidateSet('patch', 'minor', 'major')]
    [string]$Bump = 'patch',
    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$pubspecPath = Join-Path $root 'app\pubspec.yaml'
$mirrorPubspec = 'D:\vigne\habit_journal_app\pubspec.yaml'

Set-Location -LiteralPath $root

$branch = (git rev-parse --abbrev-ref HEAD).Trim()
if ($branch -ne 'main') {
    throw "Switch to 'main' before releasing (current branch: $branch)."
}

$status = git status --porcelain
if (-not $status -and -not $DryRun) {
    throw 'No changes to release.'
}

git fetch origin --tags --force | Out-Null

$pubspecRaw = [IO.File]::ReadAllText($pubspecPath)
if ($pubspecRaw -notmatch '(?m)^version:\s*(\d+)\.(\d+)\.(\d+)(?:\+(\d+))?\s*$') {
    throw 'Could not parse version: line in app/pubspec.yaml.'
}
$pubMaj = [int]$Matches[1]
$pubMin = [int]$Matches[2]
$pubPat = [int]$Matches[3]
$pubBuild = if ($Matches[4]) { [int]$Matches[4] } else { 1 }

# Compare against highest existing v* tag so local releases never collide with CI auto-releases.
$baseMaj = $pubMaj
$baseMin = $pubMin
$basePat = $pubPat
$tagLines = @(git tag --list 'v[0-9]*.[0-9]*.[0-9]*')
foreach ($t in $tagLines) {
    if ($t -match '^v(\d+)\.(\d+)\.(\d+)$') {
        $tMaj = [int]$Matches[1]
        $tMin = [int]$Matches[2]
        $tPat = [int]$Matches[3]
        if (
            $tMaj -gt $baseMaj -or
            ($tMaj -eq $baseMaj -and $tMin -gt $baseMin) -or
            ($tMaj -eq $baseMaj -and $tMin -eq $baseMin -and $tPat -gt $basePat)
        ) {
            $baseMaj = $tMaj
            $baseMin = $tMin
            $basePat = $tPat
        }
    }
}

switch ($Bump) {
    'major' {
        $nextMaj = $baseMaj + 1
        $nextMin = 0
        $nextPat = 0
    }
    'minor' {
        $nextMaj = $baseMaj
        $nextMin = $baseMin + 1
        $nextPat = 0
    }
    default {
        $nextMaj = $baseMaj
        $nextMin = $baseMin
        $nextPat = $basePat + 1
    }
}

$nextBuild = [Math]::Max($pubBuild, $tagLines.Count + 1) + 1
$nextVersion = "$nextMaj.$nextMin.$nextPat"
$nextFull = "$nextVersion+$nextBuild"
$nextTag = "v$nextVersion"

if (-not $Message) {
    $Message = "Release $nextTag"
}

Write-Host "Current pubspec : $pubMaj.$pubMin.$pubPat+$pubBuild"
Write-Host "Base version    : $baseMaj.$baseMin.$basePat (tags found: $($tagLines.Count))"
Write-Host "Next release    : $nextTag (pubspec -> $nextFull)"
Write-Host "Commit message  : $Message"

if ($DryRun) {
    Write-Host 'DryRun enabled: no files modified, nothing committed or pushed.'
    exit 0
}

$updatedPubspec = [regex]::Replace(
    $pubspecRaw,
    '(?m)^version:\s*\d+\.\d+\.\d+(?:\+\d+)?',
    "version: $nextFull",
    1
)
[IO.File]::WriteAllText($pubspecPath, $updatedPubspec, [Text.UTF8Encoding]::new($false))

if (Test-Path -LiteralPath (Split-Path -Parent $mirrorPubspec)) {
    Copy-Item -LiteralPath $pubspecPath -Destination $mirrorPubspec -Force
}

git add .
$staged = git diff --cached --name-only
if ($staged | Select-String -Pattern '(^|/)key\.properties$|\.jks$|\.keystore$') {
    git reset HEAD -- | Out-Null
    throw 'Refusing to commit signing key files!'
}

git commit -m $Message
if ($LASTEXITCODE -ne 0) {
    throw "git commit failed ($LASTEXITCODE)."
}

git tag $nextTag
if ($LASTEXITCODE -ne 0) {
    throw "git tag failed ($LASTEXITCODE)."
}

git push origin main --tags
if ($LASTEXITCODE -ne 0) {
    throw "git push failed ($LASTEXITCODE)."
}

Write-Host "Pushed $nextTag. GitHub Actions is building the signed release APK."
