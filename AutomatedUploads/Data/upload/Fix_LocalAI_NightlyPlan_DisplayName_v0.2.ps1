﻿# LocalAI Nightly Plan DisplayName Hotfix v0.2
[CmdletBinding()]
param([string]$WorkspaceRoot='C:\LocalAI')
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'

function Get-Sha256([string]$Path) {
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256 -ErrorAction Stop).Hash.ToLowerInvariant()
}
function Assert-Parse([string]$Text,[string]$Label) {
    $tokens=$null; $errors=$null
    [void][System.Management.Automation.Language.Parser]::ParseInput($Text,[ref]$tokens,[ref]$errors)
    if(@($errors).Count -gt 0) { throw ('PowerShell parser check failed for {0}: {1}' -f $Label,(@($errors|ForEach-Object{$_.Message}) -join '; ')) }
}

try {
    $WorkspaceRoot=[System.IO.Path]::GetFullPath($WorkspaceRoot)
    if(-not(Test-Path -LiteralPath $WorkspaceRoot -PathType Container)){throw ('Workspace not found: '+$WorkspaceRoot)}
    $planPath=Join-Path $WorkspaceRoot 'Config\Benchmarks\Standalone\NightlyExperimentPlan.json'
    $testPath=Join-Path $WorkspaceRoot 'Tests\Benchmarks\Test-NightlyBatchRevision.ps1'
    foreach($p in @($planPath,$testPath)){if(-not(Test-Path -LiteralPath $p -PathType Leaf)){throw ('Required file missing: '+$p)}}
    $planBytes=[System.IO.File]::ReadAllBytes($planPath)
    $testBytes=[System.IO.File]::ReadAllBytes($testPath)
    $planOriginal=[System.IO.File]::ReadAllText($planPath)
    $testOriginal=[System.IO.File]::ReadAllText($testPath)
    $planChanged=$false
    $planCandidate=$planOriginal
    try {
        $planObject=$planOriginal|ConvertFrom-Json -ErrorAction Stop
        if([int]$planObject.TargetRunCount -ne 80 -or [string]$planObject.SupersedesPlanHash -ne '50fc9a74c2bbff2d4c926950921a7ec9d3708b286f34286da6d7c2608b9066d7'){
            throw 'Nightly plan identity/target does not match the approved 80-job revision.'
        }
        if([string]::IsNullOrWhiteSpace([string]$planObject.PlanId)){
            throw 'Nightly plan PlanId is missing; refusing to modify an unidentified plan.'
        }
        if(@($planObject.RequiredModelIds).Count -ne 4 -or @($planObject.ModelConditions).Count -ne 4 -or @($planObject.LaunchConditions).Count -ne 5){
            throw 'Nightly plan structure is not the expected four-model/five-condition revision.'
        }
        $displayProperty=$planObject.PSObject.Properties['DisplayName']
        if($null -ne $displayProperty) {
            if([string]$displayProperty.Value -eq 'LocalAI Nightly Qualification (80 Jobs)'){
                Write-Host 'PASS  Plan display name is already present.' -ForegroundColor Green
            } else {
                throw ('Nightly plan already has a different DisplayName: '+[string]$displayProperty.Value)
            }
        } else {
            $planObject | Add-Member -NotePropertyName DisplayName -NotePropertyValue 'LocalAI Nightly Qualification (80 Jobs)'
            $planCandidate=(ConvertTo-Json -InputObject $planObject -Depth 60) + [Environment]::NewLine
            $check=$planCandidate|ConvertFrom-Json -ErrorAction Stop
            if([string]$check.DisplayName -ne 'LocalAI Nightly Qualification (80 Jobs)'){
                throw 'Prepared plan candidate failed DisplayName readback.'
            }
            if([int]$check.TargetRunCount -ne 80 -or [string]$check.SupersedesPlanHash -ne '50fc9a74c2bbff2d4c926950921a7ec9d3708b286f34286da6d7c2608b9066d7'){
                throw 'Prepared plan serialization changed approved plan identity/target.'
            }
            $planChanged=$true
            Write-Host 'PASS  Prepared plan metadata candidate using parsed JSON object.' -ForegroundColor Green
        }
    } catch { throw ('Nightly plan validation failed: '+$_.Exception.Message) }

    $testAssert='Assert-True (-not [string]::IsNullOrWhiteSpace([string]$plan.DisplayName)) ''Nightly plan declares its queue display name'''
    $testCandidate=$testOriginal
    $testChanged=$false
    if($testOriginal.Contains($testAssert)){
        Write-Host 'PASS  Regression assertion is already present.' -ForegroundColor Green
    } else {
        if(-not $testOriginal.Contains('$plan.SupersedesPlanHash')){
            throw 'Regression-test source identity marker is missing.'
        }
        $testPattern='(?m)^[ `t]*Assert-True ([int]$plan.TargetRunCount -eq 80)[^`r`n]*

    Write-Host ''
    Write-Host ('Files requiring update: '+(@($planChanged,$testChanged)|Where-Object{$_}).Count)
    if(-not $planChanged -and -not $testChanged){
        $ps=Join-Path $PSHOME 'powershell.exe'
        & $ps -NoLogo -NoProfile -ExecutionPolicy Bypass -File $testPath -WorkspaceRoot $WorkspaceRoot
        if($LASTEXITCODE -ne 0){throw ('Regression test returned '+$LASTEXITCODE)}
        Write-Host 'DISPLAY NAME HOTFIX ALREADY PRESENT; REGRESSION TEST PASSED.' -ForegroundColor Green
        exit 0
    }

    Write-Host 'Only these files will change:' -ForegroundColor Yellow
    if($planChanged){Write-Host ('  '+$planPath)}
    if($testChanged){Write-Host ('  '+$testPath)}
    Write-Host 'The queue file and launch profiles are not modified by this hotfix.'
    $confirmation=Read-Host 'Type APPLY to add the missing plan metadata and regression assertion'
    if($confirmation -cne 'APPLY'){Write-Host 'Cancelled. No files were changed.' -ForegroundColor Yellow;exit 0}

    $stamp=Get-Date -Format 'yyyyMMdd_HHmmss_fff'
    $backupRoot=Join-Path $WorkspaceRoot ('Backups\NightlyPlanDisplayNameHotfix_v0.2\'+$stamp)
    New-Item -ItemType Directory -Path $backupRoot -Force|Out-Null
    $items=@()
    if($planChanged){$items+=@([pscustomobject]@{Path=$planPath;Label='NightlyExperimentPlan.json';OriginalBytes=$planBytes;OriginalText=$planOriginal;Candidate=$planCandidate;WriteBom=$false})}
    if($testChanged){$items+=@([pscustomobject]@{Path=$testPath;Label='Test-NightlyBatchRevision.ps1';OriginalBytes=$testBytes;OriginalText=$testOriginal;Candidate=$testCandidate;WriteBom=$true})}
    $changed=New-Object System.Collections.ArrayList
    try {
        foreach($item in $items){
            $backup=Join-Path $backupRoot ($item.Label+'.original')
            [System.IO.File]::WriteAllBytes($backup,[byte[]]$item.OriginalBytes)
            $originalHash=Get-Sha256 $backup
            if($originalHash -ne (Get-Sha256 $item.Path)){throw ('Backup hash verification failed: '+$item.Label)}
            $temp=$item.Path+'.displaynamefix.tmp'
            $rollback=$item.Path+'.displaynamefix.rollback'
            if(Test-Path -LiteralPath $temp){throw ('Temporary file already exists; refusing to overwrite: '+$temp)}
            if(Test-Path -LiteralPath $rollback){throw ('Rollback file already exists; refusing to overwrite: '+$rollback)}
            $encoding=New-Object System.Text.UTF8Encoding([bool]$item.WriteBom)
            [System.IO.File]::WriteAllText($temp,[string]$item.Candidate,$encoding)
            $tempBytes=[System.IO.File]::ReadAllBytes($temp)
            if($item.WriteBom){
                if($tempBytes.Length -lt 3 -or $tempBytes[0] -ne 0xEF -or $tempBytes[1] -ne 0xBB -or $tempBytes[2] -ne 0xBF){throw ('UTF-8 BOM verification failed: '+$item.Label)}
            } else {
                if($tempBytes.Length -ge 3 -and $tempBytes[0] -eq 0xEF -and $tempBytes[1] -eq 0xBB -and $tempBytes[2] -eq 0xBF){throw ('Unexpected BOM in JSON plan: '+$item.Label)}
            }
            if([System.IO.File]::ReadAllText($temp) -cne [string]$item.Candidate){throw ('Temporary readback mismatch: '+$item.Label)}
            $candidateHash=Get-Sha256 $temp
            [System.IO.File]::Replace($temp,$item.Path,$rollback)
            [void]$changed.Add([pscustomobject]@{Path=$item.Path;Backup=$backup;Rollback=$rollback;Label=$item.Label;OriginalSha256=$originalHash;CandidateSha256=$candidateHash})
            if((Get-Sha256 $item.Path) -ne $candidateHash){throw ('Installed candidate hash mismatch: '+$item.Label)}
            Write-Host ('REPLACED AND VERIFIED  '+$item.Label) -ForegroundColor Green
        }
        $jsonCheck=[System.IO.File]::ReadAllText($planPath)|ConvertFrom-Json -ErrorAction Stop
        if([string]$jsonCheck.DisplayName -ne 'LocalAI Nightly Qualification (80 Jobs)'){throw 'Installed plan DisplayName readback failed.'}
        Assert-Parse -Text ([System.IO.File]::ReadAllText($testPath)) -Label 'Test-NightlyBatchRevision.ps1'
        $testLog=Join-Path $backupRoot 'RegressionTest.log'
        $ps=Join-Path $PSHOME 'powershell.exe'
        & $ps -NoLogo -NoProfile -ExecutionPolicy Bypass -File $testPath -WorkspaceRoot $WorkspaceRoot 2>&1 | Tee-Object -FilePath $testLog
        $testExit=$LASTEXITCODE
        if($testExit -ne 0){throw ('Regression test failed with exit code '+$testExit)}
        foreach($item in $changed){if((Get-Sha256 $item.Path) -ne $item.CandidateSha256){throw ('Final candidate hash mismatch: '+$item.Label)}}
        foreach($item in $changed){if(Test-Path -LiteralPath $item.Rollback){Remove-Item -LiteralPath $item.Rollback -Force}}
        Write-Host ''
        Write-Host 'NIGHTLY PLAN DISPLAY NAME HOTFIX AND REGRESSION TEST PASSED.' -ForegroundColor Green
        Write-Host ('Verified backups: '+$backupRoot)
        Write-Host 'The active queue was not changed. Retry Workbench option 9 after reopening the Workbench.'
    } catch {
        $problem=$_.Exception.Message
        Write-Host ('ERROR: '+$problem) -ForegroundColor Red
        Write-Host 'Restoring changed files from verified backups...' -ForegroundColor Yellow
        $restoreFailures=New-Object System.Collections.ArrayList
        foreach($item in @($changed)){
            try{
                [System.IO.File]::Copy([string]$item.Backup,[string]$item.Path,$true)
                if((Get-Sha256 $item.Path) -ne $item.OriginalSha256){throw 'Restored hash differs from original backup.'}
                Write-Host ('RESTORED  '+$item.Label) -ForegroundColor Green
            }catch{[void]$restoreFailures.Add(($item.Label+': '+$_.Exception.Message))}
        }
        if($restoreFailures.Count -gt 0){throw ('Hotfix failed and rollback needs attention: '+($restoreFailures -join ' | '))}
        throw 'Hotfix failed. All changed files were restored and SHA-256 verified.'
    }
} catch {
    Write-Host ('HOTFIX BLOCKED: '+$_.Exception.Message) -ForegroundColor Red
    exit 1
}

        $matches=[regex]::Matches($testOriginal,$testPattern)
        if($matches.Count -ne 1){
            throw ('Regression-test semantic anchor count was '+$matches.Count+'; expected exactly one.')
        }
        $testLineEnding=if($testOriginal.Contains("`r`n")){"`r`n"}else{"`n"}
        $anchorText=$matches[0].Value
        $testCandidate=$testOriginal.Replace($anchorText,$anchorText+$testLineEnding+$testAssert)
        Assert-Parse -Text $testCandidate -Label 'Test-NightlyBatchRevision.ps1'
        $testChanged=$true
        Write-Host 'PASS  Prepared regression assertion candidate using the unique 80-job assertion.' -ForegroundColor Green
    }

    Write-Host ''
    Write-Host ('Files requiring update: '+(@($planChanged,$testChanged)|Where-Object{$_}).Count)
    if(-not $planChanged -and -not $testChanged){
        $ps=Join-Path $PSHOME 'powershell.exe'
        & $ps -NoLogo -NoProfile -ExecutionPolicy Bypass -File $testPath -WorkspaceRoot $WorkspaceRoot
        if($LASTEXITCODE -ne 0){throw ('Regression test returned '+$LASTEXITCODE)}
        Write-Host 'DISPLAY NAME HOTFIX ALREADY PRESENT; REGRESSION TEST PASSED.' -ForegroundColor Green
        exit 0
    }

    Write-Host 'Only these files will change:' -ForegroundColor Yellow
    if($planChanged){Write-Host ('  '+$planPath)}
    if($testChanged){Write-Host ('  '+$testPath)}
    Write-Host 'The queue file and launch profiles are not modified by this hotfix.'
    $confirmation=Read-Host 'Type APPLY to add the missing plan metadata and regression assertion'
    if($confirmation -cne 'APPLY'){Write-Host 'Cancelled. No files were changed.' -ForegroundColor Yellow;exit 0}

    $stamp=Get-Date -Format 'yyyyMMdd_HHmmss_fff'
    $backupRoot=Join-Path $WorkspaceRoot ('Backups\NightlyPlanDisplayNameHotfix_v0.2\'+$stamp)
    New-Item -ItemType Directory -Path $backupRoot -Force|Out-Null
    $items=@()
    if($planChanged){$items+=@([pscustomobject]@{Path=$planPath;Label='NightlyExperimentPlan.json';OriginalBytes=$planBytes;OriginalText=$planOriginal;Candidate=$planCandidate;WriteBom=$false})}
    if($testChanged){$items+=@([pscustomobject]@{Path=$testPath;Label='Test-NightlyBatchRevision.ps1';OriginalBytes=$testBytes;OriginalText=$testOriginal;Candidate=$testCandidate;WriteBom=$true})}
    $changed=New-Object System.Collections.ArrayList
    try {
        foreach($item in $items){
            $backup=Join-Path $backupRoot ($item.Label+'.original')
            [System.IO.File]::WriteAllBytes($backup,[byte[]]$item.OriginalBytes)
            $originalHash=Get-Sha256 $backup
            if($originalHash -ne (Get-Sha256 $item.Path)){throw ('Backup hash verification failed: '+$item.Label)}
            $temp=$item.Path+'.displaynamefix.tmp'
            $rollback=$item.Path+'.displaynamefix.rollback'
            if(Test-Path -LiteralPath $temp){throw ('Temporary file already exists; refusing to overwrite: '+$temp)}
            if(Test-Path -LiteralPath $rollback){throw ('Rollback file already exists; refusing to overwrite: '+$rollback)}
            $encoding=New-Object System.Text.UTF8Encoding([bool]$item.WriteBom)
            [System.IO.File]::WriteAllText($temp,[string]$item.Candidate,$encoding)
            $tempBytes=[System.IO.File]::ReadAllBytes($temp)
            if($item.WriteBom){
                if($tempBytes.Length -lt 3 -or $tempBytes[0] -ne 0xEF -or $tempBytes[1] -ne 0xBB -or $tempBytes[2] -ne 0xBF){throw ('UTF-8 BOM verification failed: '+$item.Label)}
            } else {
                if($tempBytes.Length -ge 3 -and $tempBytes[0] -eq 0xEF -and $tempBytes[1] -eq 0xBB -and $tempBytes[2] -eq 0xBF){throw ('Unexpected BOM in JSON plan: '+$item.Label)}
            }
            if([System.IO.File]::ReadAllText($temp) -cne [string]$item.Candidate){throw ('Temporary readback mismatch: '+$item.Label)}
            $candidateHash=Get-Sha256 $temp
            [System.IO.File]::Replace($temp,$item.Path,$rollback)
            [void]$changed.Add([pscustomobject]@{Path=$item.Path;Backup=$backup;Rollback=$rollback;Label=$item.Label;OriginalSha256=$originalHash;CandidateSha256=$candidateHash})
            if((Get-Sha256 $item.Path) -ne $candidateHash){throw ('Installed candidate hash mismatch: '+$item.Label)}
            Write-Host ('REPLACED AND VERIFIED  '+$item.Label) -ForegroundColor Green
        }
        $jsonCheck=[System.IO.File]::ReadAllText($planPath)|ConvertFrom-Json -ErrorAction Stop
        if([string]$jsonCheck.DisplayName -ne 'LocalAI Nightly Qualification (80 Jobs)'){throw 'Installed plan DisplayName readback failed.'}
        Assert-Parse -Text ([System.IO.File]::ReadAllText($testPath)) -Label 'Test-NightlyBatchRevision.ps1'
        $testLog=Join-Path $backupRoot 'RegressionTest.log'
        $ps=Join-Path $PSHOME 'powershell.exe'
        & $ps -NoLogo -NoProfile -ExecutionPolicy Bypass -File $testPath -WorkspaceRoot $WorkspaceRoot 2>&1 | Tee-Object -FilePath $testLog
        $testExit=$LASTEXITCODE
        if($testExit -ne 0){throw ('Regression test failed with exit code '+$testExit)}
        foreach($item in $changed){if((Get-Sha256 $item.Path) -ne $item.CandidateSha256){throw ('Final candidate hash mismatch: '+$item.Label)}}
        foreach($item in $changed){if(Test-Path -LiteralPath $item.Rollback){Remove-Item -LiteralPath $item.Rollback -Force}}
        Write-Host ''
        Write-Host 'NIGHTLY PLAN DISPLAY NAME HOTFIX AND REGRESSION TEST PASSED.' -ForegroundColor Green
        Write-Host ('Verified backups: '+$backupRoot)
        Write-Host 'The active queue was not changed. Retry Workbench option 9 after reopening the Workbench.'
    } catch {
        $problem=$_.Exception.Message
        Write-Host ('ERROR: '+$problem) -ForegroundColor Red
        Write-Host 'Restoring changed files from verified backups...' -ForegroundColor Yellow
        $restoreFailures=New-Object System.Collections.ArrayList
        foreach($item in @($changed)){
            try{
                [System.IO.File]::Copy([string]$item.Backup,[string]$item.Path,$true)
                if((Get-Sha256 $item.Path) -ne $item.OriginalSha256){throw 'Restored hash differs from original backup.'}
                Write-Host ('RESTORED  '+$item.Label) -ForegroundColor Green
            }catch{[void]$restoreFailures.Add(($item.Label+': '+$_.Exception.Message))}
        }
        if($restoreFailures.Count -gt 0){throw ('Hotfix failed and rollback needs attention: '+($restoreFailures -join ' | '))}
        throw 'Hotfix failed. All changed files were restored and SHA-256 verified.'
    }
} catch {
    Write-Host ('HOTFIX BLOCKED: '+$_.Exception.Message) -ForegroundColor Red
    exit 1
}
