[CmdletBinding()]
param()
$ErrorActionPreference='Stop'
$assertions=0
function Assert-True {param([bool]$Condition,[string]$Message) if(-not $Condition){throw ('ASSERTION FAILED: '+$Message)};$script:assertions++}
function Assert-Throws {param([scriptblock]$Action,[string]$Message) $threw=$false;try{& $Action}catch{$threw=$true};Assert-True $threw $Message}
function Get-TestHash {param([string]$Path)(Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()}
$testRoot=Join-Path $env:TEMP ('LocalAI-BaselineDemo-Package-'+[Guid]::NewGuid().ToString('N'))
$workspace=Join-Path $testRoot 'workspace'
$package=Join-Path $testRoot 'package'
New-Item -ItemType Directory -Path $workspace -Force|Out-Null
New-Item -ItemType Directory -Path $package -Force|Out-Null
try{
    $repoRoot=[System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..'))
    $toolRoot=Join-Path $repoRoot 'LocalAI\Tools\BaselineDemo'
    Copy-Item -LiteralPath (Join-Path $toolRoot 'Install-BaselineDemo.ps1') -Destination (Join-Path $package 'Install-BaselineDemo.ps1')
    Copy-Item -LiteralPath (Join-Path $toolRoot 'Rollback-BaselineDemo.ps1') -Destination (Join-Path $package 'Rollback-BaselineDemo.ps1')
    $payloadRoot=Join-Path $package 'payload'
    $relative=@(
        'Launcher/Modules/Qwen35Inference/RustingStrataLifecycle.ps1',
        'Launcher/Modules/Qwen35Inference/Qwen36BaselineConversationStore.ps1',
        'Launcher/Modules/Qwen35Inference/Qwen36BaselineChat.ps1',
        'Launcher/Modules/Qwen35Inference/Qwen36BaselineCampaignStore.ps1',
        'Launcher/Modules/Qwen35Inference/Qwen36BaselineRpg.ps1',
        'Launcher/Modules/Qwen35Inference/run.ps1',
        'Launcher/Modules/Qwen35Inference/module.json'
    )
    $actualModulePath=Join-Path $repoRoot 'LocalAI\Launcher\Modules\Qwen35Inference\module.json'
    $moduleContent=Get-Content -LiteralPath $actualModulePath -Raw -Encoding UTF8
    $module=ConvertFrom-Json $moduleContent
    # Build an isolated target with every unchanged prerequisite the real module requires.
    foreach($required in @($module.RequiredPaths)){
        $requiredPath=Join-Path $workspace ($required -replace '\\',[System.IO.Path]::DirectorySeparatorChar)
        if(@($relative|Where-Object{($_ -replace '/','\') -eq [string]$required}).Count -gt 0){continue}
        $parent=Split-Path -Parent $requiredPath
        if(-not(Test-Path -LiteralPath $parent -PathType Container)){New-Item -ItemType Directory -Path $parent -Force|Out-Null}
        Set-Content -LiteralPath $requiredPath -Value ('existing prerequisite: '+$required) -Encoding UTF8
    }
    $entries=New-Object System.Collections.ArrayList
    foreach($item in $relative){
        $destination=Join-Path $payloadRoot ($item -replace '/', [System.IO.Path]::DirectorySeparatorChar)
        $parent=Split-Path -Parent $destination
        if(-not(Test-Path -LiteralPath $parent -PathType Container)){New-Item -ItemType Directory -Path $parent -Force|Out-Null}
        if($item -eq 'Launcher/Modules/Qwen35Inference/module.json'){
            [System.IO.File]::WriteAllText($destination,$moduleContent,(New-Object System.Text.UTF8Encoding($false)))
        }else{
            [System.IO.File]::WriteAllText($destination,('synthetic new payload: '+$item),(New-Object System.Text.UTF8Encoding($false)))
        }
        $info=Get-Item -LiteralPath $destination
        [void]$entries.Add([pscustomobject]@{Path=$item;Bytes=[Int64]$info.Length;Sha256=(Get-TestHash -Path $destination)})
    }
    $manifest=[pscustomobject]@{PackageId='LOCALAI_BASELINE_QWEN_RPG_DEMO';SchemaVersion=1;SourceBranch='synthetic-test';SourceCommit=('a'*40);AcceptedQwenSourceCommit=('0e7a6c3e71adb3b00257f99ff5cf581f9f872cde');ContextProfiles=@(4096,8192,16384,32768,65536);PayloadFiles=@($entries.ToArray())}
    $manifestPath=Join-Path $package 'manifest.json'
    $manifest|ConvertTo-Json -Depth 12|Set-Content -LiteralPath $manifestPath -Encoding UTF8

    # Two files pre-exist; the other five are introduced by the package.
    $existingPaths=@($relative[0],$relative[2])
    $originalHashes=@{}
    foreach($item in $existingPaths){
        $target=Join-Path $workspace ($item -replace '/', [System.IO.Path]::DirectorySeparatorChar)
        $parent=Split-Path -Parent $target
        if(-not(Test-Path -LiteralPath $parent -PathType Container)){New-Item -ItemType Directory -Path $parent -Force|Out-Null}
        [System.IO.File]::WriteAllText($target,('original bytes: '+$item),(New-Object System.Text.UTF8Encoding($false)))
        $originalHashes[$item]=Get-TestHash -Path $target
    }

    $installOutput=& (Join-Path $package 'Install-BaselineDemo.ps1') -WorkspaceRoot $workspace -PackageRoot $package
    $installId=[string]@($installOutput|Where-Object{$_ -match '^[0-9a-fA-F]{32}$'})[-1]
    Assert-True ($installId -match '^[0-9a-fA-F]{32}$') 'Installer returns an exact transaction InstallId.'
    foreach($entry in $manifest.PayloadFiles){
        $target=Join-Path $workspace ([string]$entry.Path -replace '/', [System.IO.Path]::DirectorySeparatorChar)
        Assert-True ((Get-TestHash -Path $target) -ceq [string]$entry.Sha256) ('Installed file matches exact payload hash: '+$entry.Path)
    }
    $backupRoot=Join-Path $workspace ('Tools\BaselineDemo\Backups\'+$installId)
    Assert-True (Test-Path -LiteralPath (Join-Path $backupRoot 'transaction.json') -PathType Leaf) 'Installer records a reversible transaction manifest.'
    foreach($item in $existingPaths){
        $backup=Join-Path (Join-Path $backupRoot 'original') ($item -replace '/', [System.IO.Path]::DirectorySeparatorChar)
        Assert-True ((Get-TestHash -Path $backup) -ceq $originalHashes[$item]) ('Original file backup is byte-identical: '+$item)
    }

    & (Join-Path $package 'Rollback-BaselineDemo.ps1') -WorkspaceRoot $workspace -InstallId $installId
    foreach($item in $existingPaths){
        $target=Join-Path $workspace ($item -replace '/', [System.IO.Path]::DirectorySeparatorChar)
        Assert-True ((Get-TestHash -Path $target) -ceq $originalHashes[$item]) ('Rollback restores original bytes: '+$item)
    }
    foreach($item in @($relative|Where-Object{$existingPaths -notcontains $_})){
        $target=Join-Path $workspace ($item -replace '/', [System.IO.Path]::DirectorySeparatorChar)
        Assert-True (-not(Test-Path -LiteralPath $target)) ('Rollback removes file introduced by package: '+$item)
    }

    # A modified installed file must cause a complete preflight refusal before rollback mutates any file.
    $secondOutput=& (Join-Path $package 'Install-BaselineDemo.ps1') -WorkspaceRoot $workspace -PackageRoot $package
    $secondId=[string]@($secondOutput|Where-Object{$_ -match '^[0-9a-fA-F]{32}$'})[-1]
    $tamperedTarget=Join-Path $workspace ($relative[0] -replace '/', [System.IO.Path]::DirectorySeparatorChar)
    [System.IO.File]::AppendAllText($tamperedTarget,' user-edit')
    $otherTarget=Join-Path $workspace ($relative[2] -replace '/', [System.IO.Path]::DirectorySeparatorChar)
    $otherBefore=Get-TestHash -Path $otherTarget
    Assert-Throws { & (Join-Path $package 'Rollback-BaselineDemo.ps1') -WorkspaceRoot $workspace -InstallId $secondId } 'Rollback refuses a post-install modified file.'
    Assert-True ((Get-TestHash -Path $otherTarget) -ceq $otherBefore) 'Rollback validates every path before changing any of them.'

    # Corrupt package bytes must be rejected before target changes.
    $thirdWorkspace=Join-Path $testRoot 'corrupt-workspace'
    New-Item -ItemType Directory -Path $thirdWorkspace -Force|Out-Null
    foreach($required in @($module.RequiredPaths)){
        $requiredPath=Join-Path $thirdWorkspace ($required -replace '\\',[System.IO.Path]::DirectorySeparatorChar)
        if(@($relative|Where-Object{($_ -replace '/','\') -eq [string]$required}).Count -gt 0){continue}
        $parent=Split-Path -Parent $requiredPath
        if(-not(Test-Path -LiteralPath $parent -PathType Container)){New-Item -ItemType Directory -Path $parent -Force|Out-Null}
        Set-Content -LiteralPath $requiredPath -Value 'prerequisite' -Encoding UTF8
    }
    $corruptTarget=Join-Path $payloadRoot ($relative[1] -replace '/', [System.IO.Path]::DirectorySeparatorChar)
    [System.IO.File]::AppendAllText($corruptTarget,'tampered')
    Assert-Throws { & (Join-Path $package 'Install-BaselineDemo.ps1') -WorkspaceRoot $thirdWorkspace -PackageRoot $package } 'Installer rejects a payload whose bytes do not match manifest SHA-256.'
    Assert-True (-not(Test-Path -LiteralPath (Join-Path $thirdWorkspace ($relative[0] -replace '/', [System.IO.Path]::DirectorySeparatorChar)))) 'Corrupt package rejection occurs before writing any target payload.'

    Write-Host 'BASELINE DEMO PACKAGE INSTALL/ROLLBACK TESTS PASS' -ForegroundColor Green
    Write-Host ('PACKAGE_ASSERTION_COUNT: '+$assertions)
    exit 0
}catch{
    Write-Host ('BASELINE DEMO PACKAGE TEST FAILURE: '+$_.Exception.Message) -ForegroundColor Red
    Write-Host $_.ScriptStackTrace -ForegroundColor DarkGray
    exit 1
}finally{
    if(Test-Path -LiteralPath $testRoot -PathType Container){Remove-Item -LiteralPath $testRoot -Recurse -Force -ErrorAction SilentlyContinue}
}
