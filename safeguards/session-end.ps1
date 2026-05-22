# session-end.ps1 - Hook Stop declenche a chaque fin de tour Claude.
# Pure PowerShell 5+, ZERO appel LLM. Idempotent, silencieux, exit 0 TOUJOURS.
# Traduction 1:1 de safeguards/session-end.sh.
#
# Roles:
#  1. Resoudre la racine projet (CLAUDE_PROJECT_DIR > stdin JSON cwd > $PWD)
#  2. Lire logs/.session-start (TS=..., SHA=...) avec fallback HEAD
#  3. Calculer le diff git (stat, name-only, log)
#  4. Lister les taches Agent Teams modifiees apres .session-start
#  5. Ecrire sessions/_raw/YYYY-MM-DD_HHMM.md (UTF-8 sans BOM)
#  6. (Désactivé) Auto-commit/push retiré — déclenché désormais par /save uniquement

$ErrorActionPreference = 'Continue'

# --- Lire stdin (JSON Claude Code) sans bloquer ---
$inputText = ''
try {
    if (-not [Console]::IsInputRedirected) {
        $inputText = ''
    } else {
        $inputText = [Console]::In.ReadToEnd()
    }
} catch {
    $inputText = ''
}

# --- Extraire cwd du JSON stdin si possible ---
$cwdFromJson = ''
if ($inputText -and $inputText.Trim()) {
    try {
        $obj = $inputText | ConvertFrom-Json
        if ($obj -and $obj.cwd) {
            $cwdFromJson = [string]$obj.cwd
        }
    } catch {
        $cwdFromJson = ''
    }
}

# --- Resoudre la racine projet ---
$project = $env:CLAUDE_PROJECT_DIR
if (-not $project -and $cwdFromJson) { $project = $cwdFromJson }
if (-not $project) { $project = (Get-Location).Path }
$project = $project.TrimEnd('/', '\')

$logDir  = Join-Path $project 'logs'
$logFile = Join-Path $logDir 'session-end.log'
try { if (-not (Test-Path $logDir)) { New-Item -ItemType Directory -Path $logDir -Force | Out-Null } } catch {}

# UTF-8 sans BOM partagé pour toutes les écritures (cohérence + parsing bash safe)
$script:Utf8NoBom = New-Object System.Text.UTF8Encoding($false)

function Write-Log([string]$line) {
    try {
        # Append en bytes UTF-8 sans BOM (Add-Content -Encoding UTF8 cree un fichier avec BOM la 1ere fois)
        [System.IO.File]::AppendAllText($logFile, $line + [Environment]::NewLine, $script:Utf8NoBom)
    } catch {}
}

try {
    Write-Log ("==== {0} session-end.ps1 run ====" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'))
    Write-Log ("[info] PROJECT={0}" -f $project)

    # 2. Skip si pas de .git
    $gitDir = Join-Path $project '.git'
    if (-not (Test-Path $gitDir)) {
        Write-Log ("[skip] {0} n'est pas un depot git" -f $project)
        exit 0
    }

    # 3. Lire .session-start (TS=..., SHA=...)
    $sessionStartFile = Join-Path $logDir '.session-start'
    $startTs = ''
    $baseSha = ''
    if (Test-Path $sessionStartFile) {
        try {
            $lines = Get-Content -Path $sessionStartFile -ErrorAction SilentlyContinue
            foreach ($ln in $lines) {
                if ($ln -match '^TS=(.*)$')  { $startTs = $Matches[1] }
                if ($ln -match '^SHA=(.*)$') { $baseSha = $Matches[1] }
            }
        } catch {}
    }

    # Fallback : HEAD si pas de SHA
    if (-not $baseSha) {
        try {
            $baseSha = (& git -C $project rev-parse HEAD 2>$null)
            if ($LASTEXITCODE -ne 0) { $baseSha = '' }
        } catch { $baseSha = '' }
        Write-Log ("[warn] .session-start absent ou incomplet, fallback BASE_SHA={0}" -f $baseSha)
    }

    if (-not $startTs) {
        $startTs = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss')
    }

    $endTs = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss')

    # 4. Calculer les diffs
    $diffStat = ''
    $diffFiles = ''
    $diffLog = ''
    if ($baseSha) {
        try {
            $diffStat = (& git -C $project diff --stat "$baseSha..HEAD" 2>$null) -join "`n"
            if ($diffStat) {
                $diffStatLines = $diffStat -split "`n"
                if ($diffStatLines.Count -gt 200) {
                    $diffStat = ($diffStatLines | Select-Object -Last 200) -join "`n"
                }
            }
        } catch { $diffStat = '' }
        try {
            $diffFiles = (& git -C $project diff --name-only "$baseSha..HEAD" 2>$null) -join "`n"
        } catch { $diffFiles = '' }
        try {
            $diffLog = (& git -C $project log --oneline "$baseSha..HEAD" 2>$null) -join "`n"
        } catch { $diffLog = '' }
    }

    # 5. Lister les taches Agent Teams recentes (mtime > .session-start)
    $agentTasks = ''
    $tasksDir = Join-Path $env:USERPROFILE '.claude\tasks'
    if (Test-Path $tasksDir) {
        try {
            $refMtime = $null
            if (Test-Path $sessionStartFile) {
                try { $refMtime = (Get-Item $sessionStartFile).LastWriteTime } catch { $refMtime = $null }
            }
            if (-not $refMtime) { $refMtime = (Get-Date).AddHours(-24) }

            $jsonFiles = Get-ChildItem -Path $tasksDir -Recurse -Filter *.json -ErrorAction SilentlyContinue |
                Where-Object { $_.LastWriteTime -ge $refMtime }

            $seen = @{}
            $lines = @()
            foreach ($jf in $jsonFiles) {
                try {
                    $raw = Get-Content -Path $jf.FullName -Raw -ErrorAction Stop
                    if (-not $raw) { continue }
                    $data = $raw | ConvertFrom-Json
                } catch { continue }

                $items = if ($data -is [System.Array]) { $data } else { @($data) }
                foreach ($item in $items) {
                    if (-not $item) { continue }
                    $status = if ($item.status) { [string]$item.status } else { '?' }
                    $title = $null
                    foreach ($k in @('title','subject','name','description')) {
                        if ($item.PSObject.Properties.Name -contains $k -and $item.$k) {
                            $title = [string]$item.$k
                            if ($k -eq 'description' -and $title.Length -gt 80) { $title = $title.Substring(0,80) }
                            break
                        }
                    }
                    if (-not $title) { $title = '(untitled)' }
                    if ($title.Length -gt 120) { $title = $title.Substring(0,120) }

                    $assignee = ''
                    foreach ($k in @('assignee','owner','agent','agentId')) {
                        if ($item.PSObject.Properties.Name -contains $k -and $item.$k) {
                            $assignee = [string]$item.$k
                            break
                        }
                    }

                    $key = "$status|$title|$assignee"
                    if ($seen.ContainsKey($key)) { continue }
                    $seen[$key] = $true

                    $line = "- [$status] $title"
                    if ($assignee) { $line += " (@$assignee)" }
                    $lines += $line
                }
            }
            $agentTasks = ($lines -join "`n")
        } catch {
            $agentTasks = ''
        }
    }

    # 6. Ecrire sessions/_raw/YYYY-MM-DD_HHMM.md (UTF-8 sans BOM)
    $rawDir = Join-Path $project 'sessions\_raw'
    try { if (-not (Test-Path $rawDir)) { New-Item -ItemType Directory -Path $rawDir -Force | Out-Null } } catch {}
    $stamp = (Get-Date -Format 'yyyy-MM-dd_HHmm')
    $outFile = Join-Path $rawDir "$stamp.md"

    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine("# Raw session log $([char]0x2014) $endTs")
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine("- Start: $startTs")
    [void]$sb.AppendLine("- End: $endTs")
    [void]$sb.AppendLine("- Project: $project")
    $shaShown = if ($baseSha) { $baseSha } else { '<none>' }
    [void]$sb.AppendLine("- Base SHA: $shaShown")
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('## Files changed')
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('```')
    if ($diffFiles) { [void]$sb.AppendLine($diffFiles) } else { [void]$sb.AppendLine('(no changes)') }
    [void]$sb.AppendLine('```')
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('## git diff --stat')
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('```')
    if ($diffStat) { [void]$sb.AppendLine($diffStat) } else { [void]$sb.AppendLine('(no changes)') }
    [void]$sb.AppendLine('```')
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('## Commits during session')
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('```')
    if ($diffLog) { [void]$sb.AppendLine($diffLog) } else { [void]$sb.AppendLine('(no commits)') }
    [void]$sb.AppendLine('```')
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('## Agent Teams tasks touched')
    [void]$sb.AppendLine('')
    if ($agentTasks) { [void]$sb.AppendLine($agentTasks) } else { [void]$sb.AppendLine('_(none)_') }
    [void]$sb.AppendLine('')

    try {
        $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
        [System.IO.File]::WriteAllText($outFile, $sb.ToString(), $utf8NoBom)
        Write-Log ("[ok] raw log -> {0}" -f $outFile)
    } catch {
        Write-Log ("[warn] failed to write raw log: {0}" -f $_.Exception.Message)
    }

    # 7. (Desactive) Le commit/push est desormais declenche explicitement
    #    par la slash command /save (.claude/commands/save.md).
    #    Le Stop hook ne fait plus que capturer le log brut ci-dessus.
    Write-Log "[info] auto-commit desactive -- utiliser /save pour commit + push"
} catch {
    try { Write-Log ("[error] uncaught: {0}" -f $_.Exception.Message) } catch {}
}

exit 0
