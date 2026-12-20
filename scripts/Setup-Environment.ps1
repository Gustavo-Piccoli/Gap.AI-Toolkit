<#
.SYNOPSIS
    Configura e sincroniza o ambiente global de agentes de IA (Claude Code, Google Antigravity e ~/.agents)
    a partir do repositorio central Gap.AI-Toolkit.

.DESCRIPTION
    Script idempotente compativel com Windows PowerShell 5.1+ que realiza:
      1. Instalacao do Git hook local (.git/hooks/pre-commit) no repositorio Gap.AI-Toolkit.
      2. Remocao segura de skills legadas (gustavo-*, so com -RemoveLegacyGustavoSkills $true: Junctions sao
         removidas, pastas reais sao movidas para <raiz>\skills-legacy-backup\<data-hora>) e de Junctions gap-*
         orfas (destino removido ou renomeado),
         e criacao de Junctions para todas as skills (gap-*) em ~/.claude/skills, ~/.agents/skills e
         ~/.gemini/config/skills.
      3. Geracao do arquivo global ~/.claude/CLAUDE.md importando rules/AGENTS.md e overlays locais/corporativos
         (ex.: ~/.claude/CLAUDE.*.md) quando presentes na maquina.
      4. Sincronizacao do plugin global user-preferences do Google Antigravity (~/.gemini/config/plugins/user-preferences).
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string]$ToolkitRoot = "",

    [Parameter(Mandatory = $false)]
    [bool]$RemoveLegacyGustavoSkills = $false
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if ([string]::IsNullOrWhiteSpace($ToolkitRoot)) {
    $scriptDir = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Definition }
    $ToolkitRoot = Split-Path -Parent $scriptDir
}
$ToolkitRoot = (Resolve-Path -LiteralPath $ToolkitRoot).Path.TrimEnd('\', '/')
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$runTimestamp = Get-Date -Format 'yyyyMMdd-HHmmss'

Write-Host "=== Gap.AI-Toolkit :: Setup-Environment ===" -ForegroundColor Cyan
Write-Host "ToolkitRoot: $ToolkitRoot" -ForegroundColor Gray

function Remove-DirectoryOrJunctionSafe {
    param(
        [Parameter(Mandatory = $true)]
        [string]$LiteralPath
    )

    if (-not (Test-Path -LiteralPath $LiteralPath)) {
        return
    }

    $item = Get-Item -LiteralPath $LiteralPath -Force
    $isReparsePoint = ($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0

    if ($isReparsePoint) {
        $null = & cmd.exe /c "rmdir `"$LiteralPath`"" 2>&1
        if (Test-Path -LiteralPath $LiteralPath) {
            [System.IO.Directory]::Delete($LiteralPath, $false)
        }
    }
    else {
        Remove-Item -LiteralPath $LiteralPath -Recurse -Force
    }
}

function Set-DirectoryJunction {
    param(
        [Parameter(Mandatory = $true)]
        [string]$LinkPath,

        [Parameter(Mandatory = $true)]
        [string]$TargetPath
    )

    $parentDir = Split-Path -Parent $LinkPath
    if (-not (Test-Path -LiteralPath $parentDir)) {
        $null = New-Item -ItemType Directory -Path $parentDir -Force
    }

    if (Test-Path -LiteralPath $LinkPath) {
        Remove-DirectoryOrJunctionSafe -LiteralPath $LinkPath
    }

    $output = & cmd.exe /c "mklink /J `"$LinkPath`" `"$TargetPath`"" 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw "Falha ao criar Junction '$LinkPath' -> '$TargetPath': $output"
    }
}

# ---------------------------------------------------------------------------
# 1. Git Hook Local (Gap.AI-Toolkit/.git/hooks/pre-commit)
# ---------------------------------------------------------------------------
$gitDir = Join-Path $ToolkitRoot ".git"
$sourcePreCommit = Join-Path $ToolkitRoot "scripts\hooks\pre-commit"
if ((Test-Path -LiteralPath $gitDir) -and (Test-Path -LiteralPath $sourcePreCommit)) {
    $hooksDir = Join-Path $gitDir "hooks"
    if (-not (Test-Path -LiteralPath $hooksDir)) {
        $null = New-Item -ItemType Directory -Path $hooksDir -Force
    }
    $targetPreCommit = Join-Path $hooksDir "pre-commit"
    Copy-Item -LiteralPath $sourcePreCommit -Destination $targetPreCommit -Force
    Write-Host "[1/4] Git hook pre-commit instalado em: $targetPreCommit" -ForegroundColor Green

    $patternsFile = if ($env:GAP_SENSITIVE_PATTERNS_FILE) { $env:GAP_SENSITIVE_PATTERNS_FILE } else { Join-Path $HOME ".config\gap-toolkit\sensitive-patterns.txt" }
    if (-not (Test-Path -LiteralPath $patternsFile)) {
        Write-Host "      Aviso: arquivo de padroes sensiveis locais ausente ($patternsFile)." -ForegroundColor Yellow
        Write-Host "      Copie scripts\sensitive-patterns.example.txt para esse caminho e preencha com os padroes da sua organizacao." -ForegroundColor Yellow
    }
}
else {
    Write-Host "[1/4] Git hook pre-commit ignorado (.git ou scripts/hooks/pre-commit ausente)." -ForegroundColor Yellow
}

# ---------------------------------------------------------------------------
# 2. Skills (gap-*) via Junctions em ~/.claude/skills, ~/.agents/skills e ~/.gemini/config/skills
# ---------------------------------------------------------------------------
$skillTargetRoots = @(
    (Join-Path $HOME ".claude\skills"),
    (Join-Path $HOME ".agents\skills"),
    (Join-Path $HOME ".gemini\config\skills")
)

foreach ($dir in $skillTargetRoots) {
    if (-not (Test-Path -LiteralPath $dir)) {
        $null = New-Item -ItemType Directory -Path $dir -Force
    }

    if ($RemoveLegacyGustavoSkills) {
        $legacyItems = @(Get-ChildItem -LiteralPath $dir -Filter "gustavo-*" -Force -ErrorAction SilentlyContinue)
        foreach ($legacy in $legacyItems) {
            $isLink = ($legacy.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0
            if ($isLink) {
                Remove-DirectoryOrJunctionSafe -LiteralPath $legacy.FullName
                Write-Host "      Junction legada removida: $($legacy.FullName)" -ForegroundColor DarkYellow
            }
            else {
                # Pasta real: move para backup (fora da pasta de skills, para nao ser carregada) em vez de apagar.
                $backupDir = Join-Path (Split-Path -Parent $dir) "skills-legacy-backup\$runTimestamp"
                if (-not (Test-Path -LiteralPath $backupDir)) {
                    $null = New-Item -ItemType Directory -Path $backupDir -Force
                }
                Move-Item -LiteralPath $legacy.FullName -Destination $backupDir
                Write-Host "      Skill legada movida para backup: $($legacy.FullName) -> $backupDir" -ForegroundColor DarkYellow
            }
        }
    }

    # Remove Junctions gap-* orfas (destino removido ou renomeado no toolkit)
    $gapLinks = @(Get-ChildItem -LiteralPath $dir -Filter "gap-*" -Force -ErrorAction SilentlyContinue |
        Where-Object { ($_.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0 })
    foreach ($gapLink in $gapLinks) {
        # Test-Path no proprio link devolve $true mesmo com destino ausente; testa-se o destino.
        $linkTarget = @($gapLink.Target) | Select-Object -First 1
        if ([string]::IsNullOrWhiteSpace($linkTarget) -or -not (Test-Path -LiteralPath $linkTarget)) {
            Remove-DirectoryOrJunctionSafe -LiteralPath $gapLink.FullName
            Write-Host "      Junction orfa removida: $($gapLink.FullName)" -ForegroundColor DarkYellow
        }
    }
}

$toolkitSkillsDir = Join-Path $ToolkitRoot "skills"
$linkedSkillsCount = 0
if (Test-Path -LiteralPath $toolkitSkillsDir) {
    $gapSkills = Get-ChildItem -LiteralPath $toolkitSkillsDir -Directory -Filter "gap-*" | Sort-Object Name
    foreach ($skill in $gapSkills) {
        foreach ($targetRoot in $skillTargetRoots) {
            $linkPath = Join-Path $targetRoot $skill.Name
            Set-DirectoryJunction -LinkPath $linkPath -TargetPath $skill.FullName
        }
        $linkedSkillsCount++
    }
}
Write-Host "[2/4] $linkedSkillsCount skills 'gap-*' vinculadas via Junction em ~/.claude/skills, ~/.agents/skills e ~/.gemini/config/skills." -ForegroundColor Green

# ---------------------------------------------------------------------------
# 3. Regras Globais do Claude (~/.claude/CLAUDE.md)
# ---------------------------------------------------------------------------
$claudeDir = Join-Path $HOME ".claude"
if (-not (Test-Path -LiteralPath $claudeDir)) {
    $null = New-Item -ItemType Directory -Path $claudeDir -Force
}

# No @import do Claude Code o caminho termina no primeiro espaco; um espaco precisa de barra invertida antes.
$agentsRuleForwardSlash = ((Join-Path $ToolkitRoot "rules\AGENTS.md") -replace '\\', '/' -replace ' ', '\ ')
$claudeMdLines = New-Object System.Collections.Generic.List[string]
$claudeMdLines.Add("# Instrucoes Globais do Usuario")
$claudeMdLines.Add("")
$claudeMdLines.Add("@$agentsRuleForwardSlash")

$overlayFiles = @(
    Get-ChildItem -LiteralPath $claudeDir -Filter "CLAUDE.*.md" -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -ne "CLAUDE.md" -and $_.Name -ne "CLAUDE.template.md" } |
        Sort-Object Name
)

if ($overlayFiles.Count -gt 0) {
    $claudeMdLines.Add("")
    foreach ($overlay in $overlayFiles) {
        $claudeMdLines.Add("@~/.claude/$($overlay.Name)")
    }
}

$claudeMdPath = Join-Path $claudeDir "CLAUDE.md"
$claudeMdContent = ($claudeMdLines -join [Environment]::NewLine) + [Environment]::NewLine
[System.IO.File]::WriteAllText($claudeMdPath, $claudeMdContent, $utf8NoBom)
Write-Host "[3/4] Regras globais do Claude atualizadas em: $claudeMdPath (Overlays: $($overlayFiles.Count))" -ForegroundColor Green

# ---------------------------------------------------------------------------
# 4. Configuracao Global do Google Antigravity (~/.gemini/config)
# ---------------------------------------------------------------------------
$agPluginDir = Join-Path $HOME ".gemini\config\plugins\user-preferences"
$agPluginRulesDir = Join-Path $agPluginDir "rules"
if (-not (Test-Path -LiteralPath $agPluginRulesDir)) {
    $null = New-Item -ItemType Directory -Path $agPluginRulesDir -Force
}

$sourcePluginJson = Join-Path $ToolkitRoot "adapters\antigravity\plugin.json"
$targetPluginJson = Join-Path $agPluginDir "plugin.json"
if (Test-Path -LiteralPath $sourcePluginJson) {
    Copy-Item -LiteralPath $sourcePluginJson -Destination $targetPluginJson -Force
}

$sourceAgentsMd = Join-Path $ToolkitRoot "rules\AGENTS.md"
$targetAgentsMd = Join-Path $agPluginRulesDir "AGENTS.md"
if (Test-Path -LiteralPath $sourceAgentsMd) {
    Copy-Item -LiteralPath $sourceAgentsMd -Destination $targetAgentsMd -Force
}
Write-Host "[4/4] Plugin global 'user-preferences' e rules/AGENTS.md sincronizados no Antigravity." -ForegroundColor Green

Write-Host "=== Setup concluido com sucesso! ===" -ForegroundColor Cyan
