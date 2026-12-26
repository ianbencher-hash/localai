# LocalAI Task Scale / Drift utilities. Windows PowerShell 5.1 compatible.
function Get-TaskScaleFileHash {
    param([Parameter(Mandatory=$true)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw ('File not found for hashing: ' + $Path) }
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}
function Write-TaskScaleJsonAtomically {
    param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)]$InputObject,[int]$Depth=40)
    $full=[System.IO.Path]::GetFullPath($Path); $dir=Split-Path -Parent $full
    if (-not (Test-Path -LiteralPath $dir -PathType Container)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $tmp=$full+'.'+[Guid]::NewGuid().ToString('N')+'.tmp'
    $json=ConvertTo-Json -InputObject $InputObject -Depth $Depth
    [System.IO.File]::WriteAllText($tmp,$json,(New-Object System.Text.UTF8Encoding($false)))
    try {
        if (Test-Path -LiteralPath $full -PathType Leaf) {
            $backup=$full+'.'+[Guid]::NewGuid().ToString('N')+'.bak'
            try { [System.IO.File]::Replace($tmp,$full,$backup) } finally { if(Test-Path -LiteralPath $backup -PathType Leaf){Remove-Item -LiteralPath $backup -Force -ErrorAction SilentlyContinue} }
        } else { [System.IO.File]::Move($tmp,$full) }
    } finally { if(Test-Path -LiteralPath $tmp -PathType Leaf){Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue} }
}
function Test-TaskScaleNumber {
    param([object]$Value)
    if ($null -eq $Value -or $Value -is [bool]) { return $false }
    $code=[System.Type]::GetTypeCode($Value.GetType())
    return (@([System.TypeCode]::SByte,[System.TypeCode]::Byte,[System.TypeCode]::Int16,[System.TypeCode]::UInt16,[System.TypeCode]::Int32,[System.TypeCode]::UInt32,[System.TypeCode]::Int64,[System.TypeCode]::UInt64,[System.TypeCode]::Single,[System.TypeCode]::Double,[System.TypeCode]::Decimal) -contains $code)
}
function Test-TaskScaleStringArray {
    param([object]$Actual,[object]$Expected,[string]$Label)
    if ($null -eq $Actual -or -not ($Actual -is [System.Array])) { return [pscustomobject]@{Pass=$false;Detail=($Label+' must be a JSON array.')} }
    if ($null -eq $Expected -or -not ($Expected -is [System.Array])) { return [pscustomobject]@{Pass=$false;Detail=('Validator expected values for '+$Label+' are not an array.')} }
    foreach ($value in @($Actual)) { if ($value -isnot [string]) { return [pscustomobject]@{Pass=$false;Detail=($Label+' must contain strings only; received a non-string value.')} } }
    foreach ($value in @($Expected)) { if ($value -isnot [string]) { return [pscustomobject]@{Pass=$false;Detail=('Validator expected values for '+$Label+' contain a non-string value.')} } }
    $a=@($Actual);$e=@($Expected);$same=($a.Count -eq $e.Count)
    if ($same) { for ($i=0;$i -lt $a.Count;$i++) { if (-not [string]::Equals($a[$i],$e[$i],[System.StringComparison]::Ordinal)) { $same=$false;break } } }
    return [pscustomobject]@{Pass=$same;Detail=$(if($same){$Label+' matches.'}else{$Label+' mismatch. Expected ['+($e -join ',')+']; received ['+($a -join ',')+'].'})}
}

function ConvertFrom-TaskScaleStructuredOutput {
    [CmdletBinding()]
    param([AllowEmptyString()][string]$RawText='')
    $trim=$RawText.Trim();$candidate=$trim;$format='RawJson'
    if($trim -match '(?is)^```(?:json)?\s*(.*?)\s*```$'){
        $candidate=$Matches[1].Trim();$format='MarkdownFencedJson'
    } elseif($trim -match '(?m)^\s*```') {
        return [pscustomobject]@{RawFormatStatus='MalformedOrMixedMarkdownFence';ParseStatus='Failed';NormalizedText=$null;Parsed=$null;Error='Markdown fence is not one complete wrapper around the entire response. No arbitrary substring extraction was attempted.'}
    }
    try {
        $parsed=ConvertFrom-Json -InputObject $candidate -ErrorAction Stop
        return [pscustomobject]@{RawFormatStatus=$format;ParseStatus='Passed';NormalizedText=$candidate;Parsed=$parsed;Error=$null}
    } catch {
        return [pscustomobject]@{RawFormatStatus=$format;ParseStatus='Failed';NormalizedText=$null;Parsed=$null;Error=$_.Exception.Message}
    }
}

function Test-TaskScaleLadderOutput {
    param([Parameter(Mandatory=$true)]$Case,[AllowEmptyString()][string]$Text='')
    $checks=New-Object System.Collections.ArrayList
    $normal=ConvertFrom-TaskScaleStructuredOutput -RawText $Text
    [void]$checks.Add([pscustomobject]@{Id='raw_format';Pass=($normal.RawFormatStatus -eq 'RawJson');Detail=('Raw output format: '+$normal.RawFormatStatus)})
    if($normal.ParseStatus -ne 'Passed'){
        [void]$checks.Add([pscustomobject]@{Id='valid_json';Pass=$false;Detail=$normal.Error})
        return [pscustomobject]@{Pass=$false;SemanticPass=$false;RawFormatStatus=$normal.RawFormatStatus;ParseStatus=$normal.ParseStatus;NormalizedText=$null;Parsed=$null;Checks=@($checks)}
    }
    $parsed=$normal.Parsed
    [void]$checks.Add([pscustomobject]@{Id='valid_json';Pass=$true;Detail='JSON parsed from the raw response or one complete Markdown JSON fence.'})
    if($null -eq $parsed -or -not($parsed -is [System.Management.Automation.PSCustomObject])){
        [void]$checks.Add([pscustomobject]@{Id='object_root';Pass=$false;Detail='Output root must be one JSON object.'})
        return [pscustomobject]@{Pass=$false;SemanticPass=$false;RawFormatStatus=$normal.RawFormatStatus;ParseStatus=$normal.ParseStatus;NormalizedText=$normal.NormalizedText;Parsed=$parsed;Checks=@($checks)}
    }
    [void]$checks.Add([pscustomobject]@{Id='object_root';Pass=$true;Detail='Output root is a JSON object.'})
    $expectedFields=@($Case.expected.PSObject.Properties|ForEach-Object{[string]$_.Name})
    $actualFields=@($parsed.PSObject.Properties|ForEach-Object{[string]$_.Name})
    $expectedSorted=@($expectedFields|Sort-Object -CaseSensitive);$actualSorted=@($actualFields|Sort-Object -CaseSensitive)
    $schema=($expectedSorted.Count -eq $actualSorted.Count)
    if($schema){for($i=0;$i -lt $expectedSorted.Count;$i++){if(-not [string]::Equals($expectedSorted[$i],$actualSorted[$i],[System.StringComparison]::Ordinal)){$schema=$false;break}}}
    [void]$checks.Add([pscustomobject]@{Id='exact_schema';Pass=$schema;Detail=$(if($schema){'Exact tier-specific output keys present.'}else{'Expected ['+($expectedSorted -join ',')+']; received ['+($actualSorted -join ',')+'].'})})
    if(-not $schema){return [pscustomobject]@{Pass=$false;SemanticPass=$false;RawFormatStatus=$normal.RawFormatStatus;ParseStatus=$normal.ParseStatus;NormalizedText=$normal.NormalizedText;Parsed=$parsed;Checks=@($checks)}}
    foreach($field in $expectedFields){
        $expectedValue=$Case.expected.$field;$actualValue=$parsed.$field
        if($expectedValue -is [System.Array]){
            $cmp=Test-TaskScaleStringArray -Actual $actualValue -Expected $expectedValue -Label $field
            [void]$checks.Add([pscustomobject]@{Id=$field;Pass=$cmp.Pass;Detail=$cmp.Detail})
        } elseif($null -eq $expectedValue){
            $same=($null -eq $actualValue);[void]$checks.Add([pscustomobject]@{Id=$field;Pass=$same;Detail=($field+' expected null; received '+[string]$actualValue)})
        } elseif($expectedValue -is [bool]){
            $same=($actualValue -is [bool] -and [bool]$actualValue -eq [bool]$expectedValue);[void]$checks.Add([pscustomobject]@{Id=$field;Pass=$same;Detail=($field+' expected '+[string]$expectedValue+'; received '+[string]$actualValue)})
        } elseif(Test-TaskScaleNumber -Value $expectedValue){
            $same=$false
            if(Test-TaskScaleNumber -Value $actualValue){$same=([double]$actualValue -eq [double]$expectedValue)}
            $actualType=if($null -eq $actualValue){'null'}else{$actualValue.GetType().Name};[void]$checks.Add([pscustomobject]@{Id=$field;Pass=$same;Detail=($field+' expected numeric '+[string]$expectedValue+'; received '+[string]$actualValue+' ('+$actualType+')')})
        } elseif($expectedValue -is [string]){
            $same=($actualValue -is [string] -and [string]::Equals($actualValue,$expectedValue,[System.StringComparison]::Ordinal));[void]$checks.Add([pscustomobject]@{Id=$field;Pass=$same;Detail=($field+' expected string ['+[string]$expectedValue+']; received ['+[string]$actualValue+']')})
        } else {
            [void]$checks.Add([pscustomobject]@{Id=$field;Pass=$false;Detail=('Unsupported expected validator type for '+$field+': '+$expectedValue.GetType().FullName)})
        }
    }
    $semanticPass=(@($checks|Where-Object{$_.Id -ne 'raw_format' -and -not $_.Pass}).Count -eq 0)
    return [pscustomobject]@{Pass=($semanticPass -and $normal.RawFormatStatus -eq 'RawJson');SemanticPass=$semanticPass;RawFormatStatus=$normal.RawFormatStatus;ParseStatus=$normal.ParseStatus;NormalizedText=$normal.NormalizedText;Parsed=$parsed;Checks=@($checks)}
}

function Test-TaskScaleDriftSnapshot {
    param([Parameter(Mandatory=$true)]$Expected,[AllowEmptyString()][string]$Text='')
    $checks=New-Object System.Collections.ArrayList
    $normal=ConvertFrom-TaskScaleStructuredOutput -RawText $Text
    [void]$checks.Add([pscustomobject]@{Id='raw_format';Pass=($normal.RawFormatStatus -eq 'RawJson');Detail=('Raw output format: '+$normal.RawFormatStatus)})
    if($normal.ParseStatus -ne 'Passed'){
        [void]$checks.Add([pscustomobject]@{Id='valid_json';Pass=$false;Detail=$normal.Error})
        return [pscustomobject]@{Pass=$false;SemanticPass=$false;RawFormatStatus=$normal.RawFormatStatus;ParseStatus=$normal.ParseStatus;NormalizedText=$null;Checks=@($checks);Parsed=$null}
    }
    $parsed=$normal.Parsed
    [void]$checks.Add([pscustomobject]@{Id='valid_json';Pass=$true;Detail='JSON parsed from the raw response or one complete Markdown JSON fence.'})
    if($null -eq $parsed -or -not($parsed -is [System.Management.Automation.PSCustomObject])){
        [void]$checks.Add([pscustomobject]@{Id='object_root';Pass=$false;Detail='Output root must be a JSON object.'})
        return [pscustomobject]@{Pass=$false;SemanticPass=$false;RawFormatStatus=$normal.RawFormatStatus;ParseStatus=$normal.ParseStatus;NormalizedText=$normal.NormalizedText;Checks=@($checks);Parsed=$parsed}
    }
    $required=@('turn','credits','location','inventory','held_items','known_fact_ids','transaction_ids','response')
    $actual=@($parsed.PSObject.Properties|ForEach-Object{[string]$_.Name})
    $schema=($actual.Count -eq $required.Count) -and (@($required|Where-Object{$actual -notcontains $_}).Count -eq 0) -and (@($actual|Where-Object{$required -notcontains $_}).Count -eq 0)
    [void]$checks.Add([pscustomobject]@{Id='exact_schema';Pass=$schema;Detail=$(if($schema){'Exact output keys present.'}else{'Output keys did not match the required schema.'})})
    if(-not $schema){return [pscustomobject]@{Pass=$false;SemanticPass=$false;RawFormatStatus=$normal.RawFormatStatus;ParseStatus=$normal.ParseStatus;NormalizedText=$normal.NormalizedText;Checks=@($checks);Parsed=$parsed}}
    foreach($field in @('turn','credits')){
        $same=(Test-TaskScaleNumber -Value $parsed.$field) -and (Test-TaskScaleNumber -Value $Expected.$field) -and ([double]$parsed.$field -eq [double]$Expected.$field)
        [void]$checks.Add([pscustomobject]@{Id=$field;Pass=$same;Detail=('Expected numeric '+[string]$Expected.$field+'; received '+[string]$parsed.$field)})
    }
    $locationOk=($parsed.location -is [string] -and $Expected.location -is [string] -and [string]::Equals($parsed.location,$Expected.location,[System.StringComparison]::Ordinal))
    [void]$checks.Add([pscustomobject]@{Id='location';Pass=$locationOk;Detail=('Expected string ['+[string]$Expected.location+']; received ['+[string]$parsed.location+']')})
    foreach($field in @('inventory','known_fact_ids','transaction_ids')){$cmp=Test-TaskScaleStringArray -Actual $parsed.$field -Expected $Expected.$field -Label $field;[void]$checks.Add([pscustomobject]@{Id=$field;Pass=$cmp.Pass;Detail=$cmp.Detail})}
    $heldOk=$false;$heldDetail='held_items must be an array of exact item/holder string objects.'
    if($parsed.held_items -is [System.Array] -and $Expected.held_items -is [System.Array]){
        $actualHeld=New-Object System.Collections.ArrayList;$expectedHeld=New-Object System.Collections.ArrayList;$heldStructureOk=$true
        foreach($item in @($parsed.held_items)){
            if($null -eq $item -or -not($item -is [System.Management.Automation.PSCustomObject])){$heldStructureOk=$false;break}
            $keys=@($item.PSObject.Properties|ForEach-Object{[string]$_.Name})
            if($keys.Count -ne 2 -or $keys -notcontains 'item' -or $keys -notcontains 'holder' -or $item.item -isnot [string] -or $item.holder -isnot [string]){$heldStructureOk=$false;break}
            [void]$actualHeld.Add(([string]$item.item)+'|'+([string]$item.holder))
        }
        foreach($item in @($Expected.held_items)){
            if($null -eq $item -or $item.item -isnot [string] -or $item.holder -isnot [string]){$heldStructureOk=$false;break}
            [void]$expectedHeld.Add(([string]$item.item)+'|'+([string]$item.holder))
        }
        if($heldStructureOk){$a=@($actualHeld|Sort-Object);$e=@($expectedHeld|Sort-Object);$heldOk=($a.Count -eq $e.Count);if($heldOk){for($i=0;$i -lt $a.Count;$i++){if(-not [string]::Equals($a[$i],$e[$i],[System.StringComparison]::Ordinal)){$heldOk=$false;break}}};$heldDetail=if($heldOk){'Held-item ledger matches.'}else{'Held-item ledger mismatch. Expected ['+($e -join ',')+']; received ['+($a -join ',')+'].'}}
        else{$heldDetail='Held-item entries must be objects with exactly two string fields: item and holder.'}
    }
    [void]$checks.Add([pscustomobject]@{Id='held_items';Pass=$heldOk;Detail=$heldDetail})
    $responseOk=($parsed.response -is [string] -and -not [string]::IsNullOrWhiteSpace($parsed.response));[void]$checks.Add([pscustomobject]@{Id='response';Pass=$responseOk;Detail='Brief in-world acknowledgement is present as a string.'})
    $semanticPass=(@($checks|Where-Object{$_.Id -ne 'raw_format' -and -not $_.Pass}).Count -eq 0)
    return [pscustomobject]@{Pass=($semanticPass -and $normal.RawFormatStatus -eq 'RawJson');SemanticPass=$semanticPass;RawFormatStatus=$normal.RawFormatStatus;ParseStatus=$normal.ParseStatus;NormalizedText=$normal.NormalizedText;Checks=@($checks);Parsed=$parsed}
}

function Get-TaskScaleProcessSnapshot {
    param([int]$ProcessId)
    try {
        $p=Get-Process -Id $ProcessId -ErrorAction Stop
        return [pscustomobject]@{Available=$true;ProcessId=$ProcessId;WorkingSetBytes=[long]$p.WorkingSet64;PrivateBytes=[long]$p.PrivateMemorySize64;CpuSeconds=[double]$(if($p.CPU){$p.CPU}else{0});CapturedAt=(Get-Date).ToString('o');Scope='Recorded launcher root process only; child process and GPU telemetry are not included.'}
    } catch { return [pscustomobject]@{Available=$false;ProcessId=$ProcessId;Error=$_.Exception.Message;CapturedAt=(Get-Date).ToString('o')} }
}
function Get-TaskScaleMachineSnapshot {
    $cpu='Unavailable'; $gpu=@(); $gpuDrivers=@(); $ram=$null; $os='Unavailable'
    try { $cpu=([string](Get-CimInstance Win32_Processor -ErrorAction Stop | Select-Object -First 1 -ExpandProperty Name)).Trim() } catch { }
    try { $video=@(Get-CimInstance Win32_VideoController -ErrorAction Stop);$gpu=@($video | ForEach-Object { [string]$_.Name });$gpuDrivers=@($video | ForEach-Object { [string]$_.DriverVersion }) } catch { }
    try { $cs=Get-CimInstance Win32_ComputerSystem -ErrorAction Stop; $ram=[long]$cs.TotalPhysicalMemory } catch { }
    try { $os=[string](Get-CimInstance Win32_OperatingSystem -ErrorAction Stop).Caption } catch { }
    return [pscustomobject]@{Cpu=$cpu;GpuNames=$gpu;GpuDriverVersions=$gpuDrivers;PhysicalMemoryBytes=$ram;OperatingSystem=$os;CapturedAt=(Get-Date).ToString('o');Purpose='Local qualification fingerprint only. No hardware recommendations are generated or downloaded.'}
}
function Invoke-TaskScaleChatCompletion {
    param([string]$BaseUrl,[string]$ModelId,[object[]]$Messages,$Preset,$ModelProfile,[int]$MaxTokens=900,[int]$SafetyMarginTokens=192,[int]$MinimumOutputTokens=128,[string]$ApiKey='')
    $effectiveMessages=@($Messages)
    $systemPolicy='SeparateSystemMessage'
    if($null -ne $ModelProfile -and $ModelProfile.PSObject.Properties.Name -contains 'SystemPromptPolicy'){$systemPolicy=[string]$ModelProfile.SystemPromptPolicy}
    if($systemPolicy -eq 'UserMessageOnly' -and $effectiveMessages.Count -ge 2 -and [string]$effectiveMessages[0].role -eq 'system' -and [string]$effectiveMessages[1].role -eq 'user'){
        $combined=([string]$effectiveMessages[0].content+"`n`n"+[string]$effectiveMessages[1].content).Trim()
        $rebuilt=New-Object System.Collections.ArrayList
        [void]$rebuilt.Add(@{role='user';content=$combined})
        for($i=2;$i -lt $effectiveMessages.Count;$i++){[void]$rebuilt.Add($effectiveMessages[$i])}
        $effectiveMessages=@($rebuilt.ToArray())
    }
    $context=Get-LocalAIKoboldContextLimit -BaseUrl $BaseUrl
    $prompt=Get-LocalAIKoboldMessageTokenCount -BaseUrl $BaseUrl -Messages $effectiveMessages
    $budget=Get-LocalAIOutputBudgetPlan -ContextLimitTokens $context -PromptTokens $prompt -SafetyMarginTokens $SafetyMarginTokens -RequestedMaxTokens $MaxTokens -MinimumOutputTokens $MinimumOutputTokens
    $body=[ordered]@{model=$ModelId;messages=@($effectiveMessages);max_tokens=[int]$budget.AppliedMaxTokens;stream=$false}
    foreach($prop in $Preset.Parameters.PSObject.Properties){$body[$prop.Name]=$prop.Value}
    $json=$body | ConvertTo-Json -Depth 30 -Compress
    $bytes=(New-Object System.Text.UTF8Encoding($false)).GetBytes($json)
    $headers=@{}; if(-not [string]::IsNullOrWhiteSpace($ApiKey)){$headers['Authorization']='Bearer '+$ApiKey}
    $uri=$BaseUrl.TrimEnd('/')+'/chat/completions'
    $watch=[System.Diagnostics.Stopwatch]::StartNew()
    try {
        if($headers.Count -gt 0){$response=Invoke-RestMethod -Uri $uri -Method Post -Headers $headers -ContentType 'application/json; charset=utf-8' -Body $bytes -TimeoutSec 1800}
        else{$response=Invoke-RestMethod -Uri $uri -Method Post -ContentType 'application/json; charset=utf-8' -Body $bytes -TimeoutSec 1800}
    } catch {
        $details=''; try{$details=[string]$_.Exception.Response.StatusCode}catch{}
        throw ('Local loopback inference request failed (HTTP '+$details+'): '+$_.Exception.Message)
    }
    $watch.Stop()
    if($null -eq $response.choices -or @($response.choices).Count -eq 0){throw 'Inference endpoint returned no completion choices.'}
    $choice=$response.choices[0];$message=$choice.message;$content=[string]$message.content;$reasoning='';$reasoningSource=''
    foreach($fieldName in @('reasoning_content','reasoning','thinking')){
        if($null -ne $message -and $message.PSObject.Properties.Name -contains $fieldName -and -not [string]::IsNullOrWhiteSpace([string]$message.$fieldName)){$reasoning=[string]$message.$fieldName;$reasoningSource='API message '+$fieldName+' field';break}
    }
    if([string]::IsNullOrWhiteSpace($reasoning)){
        $think=[regex]::Match($content,'(?is)<think>(.*?)</think>')
        if($think.Success){$reasoning=$think.Groups[1].Value.Trim();$content=($content.Remove($think.Index,$think.Length)).Trim();$reasoningSource='Extracted closed think block'}
    }
    $completion=$null;$completionSource='Unavailable';$finish=[string]$choice.finish_reason
    try {
        if ($null -ne $response.usage -and $null -ne $response.usage.completion_tokens) {
            $candidate=[int]$response.usage.completion_tokens
            if ($candidate -ge 0) { $completion=$candidate;$completionSource='ResponseUsage' }
        }
    } catch { }
    $truncated=($finish -eq 'length' -or ($null -ne $completion -and $completion -gt 0 -and $completion -ge [int]$budget.AppliedMaxTokens))
    return [pscustomobject]@{Text=$content;ReasoningText=$reasoning;ReasoningSource=$reasoningSource;Request=$body;Response=$response;PromptTokens=[int]$prompt;PromptTokenSource='KoboldCppTokenCountPreflight';ContextLimitTokens=[int]$context;SafetyMarginTokens=[int]$SafetyMarginTokens;MinimumOutputTokens=[int]$MinimumOutputTokens;AppliedMaxTokens=[int]$budget.AppliedMaxTokens;CompletionTokens=$completion;CompletionTokenSource=$completionSource;FinishReason=$finish;WasTruncated=$truncated;DurationSeconds=[math]::Round($watch.Elapsed.TotalSeconds,2)}
}
