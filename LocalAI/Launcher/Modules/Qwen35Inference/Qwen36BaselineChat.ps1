Set-StrictMode -Version 2.0

$script:Qwen36InteractiveMaxTokens = 32768
$script:Qwen36InteractiveMinimumVisibleTokens = 1024
$script:Qwen36InteractiveThinkingBudgetTokens = 16384
$script:Qwen36InteractiveContextTokens = 4096
$script:Qwen36InteractiveTemplateReserve = 384

function Get-Qwen36ContextProfiles {
    return @(
        [pscustomobject]@{Id='CTX4096';ContextTokens=4096;Label='4K baseline';Status='KnownTargetDemonstratedFallback';Experimental=$false}
        [pscustomobject]@{Id='CTX8192';ContextTokens=8192;Label='8K extended';Status='Experimental';Experimental=$true}
        [pscustomobject]@{Id='CTX16384';ContextTokens=16384;Label='16K RPG';Status='ProvisionalRpgProfile';Experimental=$true}
        [pscustomobject]@{Id='CTX32768';ContextTokens=32768;Label='32K deep context';Status='Experimental';Experimental=$true}
        [pscustomobject]@{Id='CTX65536';ContextTokens=65536;Label='64K very-deep context';Status='VeryDeepExperimental';Experimental=$true}
        [pscustomobject]@{Id='CTX131072';ContextTokens=131072;Label='128K complex RPG target';Status='TargetQualificationRequired';Experimental=$true}
    )
}

function Get-Qwen36ContextProfile {
    param([Parameter(Mandatory=$true)][int]$ContextTokens)
    $matches=@(Get-Qwen36ContextProfiles|Where-Object{[int]$_.ContextTokens -eq $ContextTokens})
    if($matches.Count -ne 1){throw ('Unsupported Qwen3.6 startup context profile: '+$ContextTokens+'. Select 4096, 8192, 16384, 32768, 65536 or 131072.')}
    return $matches[0]
}

function Read-Qwen36ContextProfileSelection {
    Write-Host ''
    Write-Host 'Qwen3.6 startup context profiles' -ForegroundColor Cyan
    foreach($profile in @(Get-Qwen36ContextProfiles)){
        $qualification=if($profile.ContextTokens -eq 4096){'known target-demonstrated fallback'}elseif($profile.ContextTokens -eq 16384){'provisional RPG choice; target qualification required'}else{'experimental; target qualification required'}
        Write-Host (' {0,5}  {1,-23} {2}' -f $profile.ContextTokens,$profile.Label,$qualification)
    }
    Write-Host 'Context is a startup property, not a live API toggle.' -ForegroundColor Yellow
    $value=Read-Host 'Context tokens (Enter = 4096 known fallback; 131072 = intended complex-RPG target)'
    if([string]::IsNullOrWhiteSpace($value)){return 4096}
    $parsed=0
    if(-not [int]::TryParse($value,[ref]$parsed)){throw 'Context selection must be an integer token count.'}
    return [int](Get-Qwen36ContextProfile -ContextTokens $parsed).ContextTokens
}
$script:Qwen36InteractiveSafetyMargin = 192

function Get-Qwen36InteractiveProperty {
    param($Object,[string]$Name,$Default=$null)
    if($null -ne $Object -and $Object -is [System.Collections.IDictionary] -and $Object.Contains($Name)){return $Object[$Name]}
    if($null -ne $Object -and $null -ne $Object.PSObject.Properties[$Name]){return $Object.$Name}
    return $Default
}

function Get-Qwen36InteractiveJsonPropertyNames {
    param($Object)
    if($null -eq $Object){return @()}
    if($Object -is [System.Collections.IDictionary]){return @($Object.Keys|ForEach-Object{[string]$_})}
    if($Object -is [System.Management.Automation.PSCustomObject]){
        return @($Object.PSObject.Properties|Where-Object{$_.MemberType -eq 'NoteProperty'}|ForEach-Object{[string]$_.Name})
    }
    return @()
}

function Test-Qwen36InteractiveJsonNumber {
    param($Value)
    if($null -eq $Value -or $Value -is [bool]){return $false}
    if([string]$Value.GetType().FullName -notmatch '^System\.(Byte|SByte|Int16|UInt16|Int32|UInt32|Int64|UInt64|Single|Double|Decimal)$'){return $false}
    try{
        $number=[double]$Value
        return (-not [double]::IsNaN($number) -and -not [double]::IsInfinity($number))
    }catch{return $false}
}

function Test-Qwen36InteractiveJsonInteger {
    param($Value)
    if($null -eq $Value -or $Value -is [bool]){return $false}
    $typeName=[string]$Value.GetType().FullName
    return ($typeName -match '^System\.(Byte|SByte|Int16|UInt16|Int32|UInt32|Int64|UInt64)$')
}

function Test-Qwen36InteractiveJsonValueParity {
    param($Expected,$Actual)
    if($null -eq $Expected -or $null -eq $Actual){return ($null -eq $Expected -and $null -eq $Actual)}

    $expectedIsArray=($Expected -is [System.Array]) -or (($Expected -is [System.Collections.IList]) -and $Expected -isnot [string] -and $Expected -isnot [System.Collections.IDictionary])
    $actualIsArray=($Actual -is [System.Array]) -or (($Actual -is [System.Collections.IList]) -and $Actual -isnot [string] -and $Actual -isnot [System.Collections.IDictionary])
    if($expectedIsArray -or $actualIsArray){
        if(-not $expectedIsArray -or -not $actualIsArray -or $Expected.Count -ne $Actual.Count){return $false}
        for($i=0;$i -lt $Expected.Count;$i++){
            if(-not (Test-Qwen36InteractiveJsonValueParity -Expected $Expected[$i] -Actual $Actual[$i])){return $false}
        }
        return $true
    }

    $expectedIsObject=($Expected -is [System.Collections.IDictionary]) -or ($Expected -is [System.Management.Automation.PSCustomObject])
    $actualIsObject=($Actual -is [System.Collections.IDictionary]) -or ($Actual -is [System.Management.Automation.PSCustomObject])
    if($expectedIsObject -or $actualIsObject){
        if(-not $expectedIsObject -or -not $actualIsObject){return $false}
        $expectedNames=@(Get-Qwen36InteractiveJsonPropertyNames -Object $Expected)
        $actualNames=@(Get-Qwen36InteractiveJsonPropertyNames -Object $Actual)
        if($expectedNames.Count -ne $actualNames.Count){return $false}
        foreach($name in $expectedNames){
            if(-not ($actualNames -ccontains [string]$name)){return $false}
            if($Expected -is [System.Collections.IDictionary]){$expectedValue=$Expected[$name]}
            else{$expectedValue=$Expected.PSObject.Properties[[string]$name].Value}
            if($Actual -is [System.Collections.IDictionary]){$actualValue=$Actual[$name]}
            else{$actualValue=$Actual.PSObject.Properties[[string]$name].Value}
            if(-not (Test-Qwen36InteractiveJsonValueParity -Expected $expectedValue -Actual $actualValue)){return $false}
        }
        return $true
    }

    if($Expected -is [string] -or $Actual -is [string]){
        return ($Expected -is [string] -and $Actual -is [string] -and [string]$Expected -ceq [string]$Actual)
    }
    if($Expected -is [bool] -or $Actual -is [bool]){
        return ($Expected -is [bool] -and $Actual -is [bool] -and [bool]$Expected -eq [bool]$Actual)
    }

    $expectedIsNumber=Test-Qwen36InteractiveJsonNumber -Value $Expected
    $actualIsNumber=Test-Qwen36InteractiveJsonNumber -Value $Actual
    if($expectedIsNumber -or $actualIsNumber){
        if(-not $expectedIsNumber -or -not $actualIsNumber){return $false}
        return ([double]$Expected -eq [double]$Actual)
    }

    if($Expected.GetType() -ne $Actual.GetType()){return $false}
    return [bool]($Expected -eq $Actual)
}

function Get-Qwen36InteractiveSemanticProfile {
    param([string]$RegistryPath='')
    if(-not [string]::IsNullOrWhiteSpace($RegistryPath)){
        $path=$RegistryPath
    }else{
        $localAiRoot=[System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..\..'))
        $path=Join-Path $localAiRoot 'Config\InferenceRuntimes\Qwen35RuntimeRegistry.json'
    }
    if(-not (Test-Path -LiteralPath $path -PathType Leaf)){throw ('Qwen runtime registry is missing; semantic profile cannot be activated: '+$path)}
    $registry=Get-Content -LiteralPath $path -Raw -Encoding UTF8|ConvertFrom-Json -ErrorAction Stop
    $models=@($registry.Models|Where-Object{[string]$_.ModelId -ceq 'Qwen3.6-35B-A3B-UD-Q2_K_XL'})
    if($models.Count -ne 1){throw 'Qwen registry must contain exactly one Qwen3.6-35B-A3B-UD-Q2_K_XL entry.'}
    $profile=$models[0].SemanticEntryProfile
    if([string]$profile.PresetId -cne 'QWEN36-THINK-BASE' -or ([string]$profile.Thinking -ne 'On' -and [string]$profile.Thinking -ne 'On/default')){
        throw 'Qwen3.6 semantic registry profile is not the approved QWEN36-THINK-BASE thinking profile.'
    }
    foreach($field in @('Temperature','TopP','TopK','MinP','PresencePenalty','RepetitionPenalty')){
        if($null -eq $profile.PSObject.Properties[$field]){throw ('Qwen3.6 semantic profile is missing required setting: '+$field)}
    }
    return $profile
}

function ConvertTo-Qwen36InteractiveSemanticProfileSnapshot {
    param([Parameter(Mandatory=$true)]$Profile)
    if($null -eq $Profile){throw 'Qwen3.6 semantic profile is missing.'}
    if([string](Get-Qwen36InteractiveProperty -Object $Profile -Name 'PresetId' -Default '') -cne 'QWEN36-THINK-BASE'){
        throw 'Qwen3.6 semantic profile snapshot does not identify QWEN36-THINK-BASE.'
    }
    $thinking=[string](Get-Qwen36InteractiveProperty -Object $Profile -Name 'Thinking' -Default '')
    if($thinking -notin @('On','On/default')){throw 'Qwen3.6 semantic profile snapshot has an unsupported Thinking value.'}
    $numbers=[ordered]@{}
    foreach($field in @('Temperature','TopP','TopK','MinP','PresencePenalty','RepetitionPenalty')){
        $property=$Profile.PSObject.Properties[$field]
        if($null -eq $property){throw ('Qwen3.6 semantic profile snapshot is missing required setting: '+$field)}
        $value=$property.Value
        if($value -isnot [System.ValueType] -or $value -is [bool]){throw ('Qwen3.6 semantic profile setting must be a JSON number: '+$field)}
        try{$number=[double]$value}catch{throw ('Qwen3.6 semantic profile setting is not numeric: '+$field)}
        if([double]::IsNaN($number) -or [double]::IsInfinity($number)){throw ('Qwen3.6 semantic profile setting must be finite: '+$field)}
        $numbers[$field]=$number
    }
    if($numbers.Temperature -lt 0){throw 'Qwen3.6 semantic profile Temperature must be non-negative.'}
    if($numbers.TopP -lt 0 -or $numbers.TopP -gt 1){throw 'Qwen3.6 semantic profile TopP must be between 0 and 1.'}
    if($numbers.TopK -lt 0 -or $numbers.TopK -gt [int]::MaxValue -or [Math]::Truncate($numbers.TopK) -ne $numbers.TopK){throw 'Qwen3.6 semantic profile TopK must be a positive 32-bit integer.'}
    if($numbers.MinP -lt 0 -or $numbers.MinP -gt 1){throw 'Qwen3.6 semantic profile MinP must be between 0 and 1.'}
    if($numbers.RepetitionPenalty -le 0){throw 'Qwen3.6 semantic profile RepetitionPenalty must be greater than zero.'}
    return [pscustomobject]@{
        PresetId='QWEN36-THINK-BASE'
        Thinking=$thinking
        Temperature=[double]$numbers.Temperature
        TopP=[double]$numbers.TopP
        TopK=[int]$numbers.TopK
        MinP=[double]$numbers.MinP
        PresencePenalty=[double]$numbers.PresencePenalty
        RepetitionPenalty=[double]$numbers.RepetitionPenalty
    }
}

function Get-Qwen36InteractiveSemanticProfileSnapshot {
    param([string]$RegistryPath='')
    $profile=Get-Qwen36InteractiveSemanticProfile -RegistryPath $RegistryPath
    return (ConvertTo-Qwen36InteractiveSemanticProfileSnapshot -Profile $profile)
}

function New-Qwen36MessagesCountRequest {
    param([string]$ApiModelId,[string]$SystemPrompt,[object[]]$History,[int]$MaxTokens=$script:Qwen36InteractiveMaxTokens,[int]$ThinkingBudgetTokens=$script:Qwen36InteractiveThinkingBudgetTokens)
    $messages=@()
    foreach($message in @($History)){
        $role=[string](Get-Qwen36InteractiveProperty -Object $message -Name 'role' -Default '')
        $content=[string](Get-Qwen36InteractiveProperty -Object $message -Name 'content' -Default '')
        if($role -notin @('user','assistant') -or [string]::IsNullOrWhiteSpace($content)){throw 'Conversation history contains an unsupported role or empty message.'}
        $messages+=,[ordered]@{role=$role;content=$content}
    }
    $body=[ordered]@{
        model=$ApiModelId
        system=$SystemPrompt
        messages=@($messages)
        max_tokens=$MaxTokens
        thinking=[ordered]@{type='enabled';budget_tokens=$ThinkingBudgetTokens}
    }
    return [pscustomobject]@{Body=$body;RequestJson=(ConvertTo-Qwen36CompactJson -Value $body);Messages=@($messages)}
}

function New-Qwen36CompletionRequest {
    param([string]$ApiModelId,[string]$SystemPrompt,[object[]]$History,[string]$UserText,[int]$MaxTokens=$script:Qwen36InteractiveMaxTokens,[int]$ThinkingBudgetTokens=$script:Qwen36InteractiveThinkingBudgetTokens,[string]$RegistryPath='',[object]$SemanticProfileSnapshot=$null)
    if($null -ne $SemanticProfileSnapshot){
        $selectedProfile=ConvertTo-Qwen36InteractiveSemanticProfileSnapshot -Profile $SemanticProfileSnapshot
    }else{
        $selectedProfile=Get-Qwen36InteractiveSemanticProfileSnapshot -RegistryPath $RegistryPath
    }
    $messages=@()
    foreach($message in @($History)){
        $role=[string](Get-Qwen36InteractiveProperty -Object $message -Name 'role' -Default '')
        $content=[string](Get-Qwen36InteractiveProperty -Object $message -Name 'content' -Default '')
        if($role -notin @('user','assistant') -or [string]::IsNullOrWhiteSpace($content)){throw 'Conversation history contains an unsupported role or empty message.'}
        $messages+=,[ordered]@{role=$role;content=$content}
    }
    if([string]::IsNullOrWhiteSpace($UserText)){throw 'User message is empty.'}
    $messages+=,[ordered]@{role='user';content=$UserText}
    $generationMessages=@([ordered]@{role='system';content=$SystemPrompt}) + @($messages)
    $body=[ordered]@{
        model=$ApiModelId
        messages=@($generationMessages)
        max_tokens=$MaxTokens
        stream=$true
        thinking_budget=$ThinkingBudgetTokens
        chat_template_kwargs=[ordered]@{enable_thinking=$true;preserve_thinking=$true;thinking_budget=$ThinkingBudgetTokens}
        temperature=[double]$selectedProfile.Temperature
        top_p=[double]$selectedProfile.TopP
        top_k=[int]$selectedProfile.TopK
        min_p=[double]$selectedProfile.MinP
        presence_penalty=[double]$selectedProfile.PresencePenalty
        frequency_penalty=0
        repeat_penalty=[double]$selectedProfile.RepetitionPenalty
    }
    return [pscustomobject]@{Body=$body;RequestJson=(ConvertTo-Qwen36CompactJson -Value $body);Messages=@($messages);SemanticProfileSnapshot=$selectedProfile}
}

function Test-Qwen36InteractiveMessageParity {
    param($CountRequest,$CompletionRequest,[object]$SemanticProfileSnapshot=$null)
    $errors=New-Object System.Collections.ArrayList
    $countBody=$CountRequest.Body;$completionBody=$CompletionRequest.Body
    $countSystem=[string](Get-Qwen36InteractiveProperty -Object $countBody -Name 'system' -Default '')
    $completionMessages=@(Get-Qwen36InteractiveProperty -Object $completionBody -Name 'messages' -Default @())
    $countModel=Get-Qwen36InteractiveProperty -Object $countBody -Name 'model' -Default $null
    $completionModel=Get-Qwen36InteractiveProperty -Object $completionBody -Name 'model' -Default $null
    if($countModel -isnot [string] -or $completionModel -isnot [string] -or [string]$countModel -cne [string]$completionModel){[void]$errors.Add('ModelIdMismatch')}
    if($completionMessages.Count -lt 2){[void]$errors.Add('CompletionMessagesMissingSystemOrUser')}
    elseif([string]$completionMessages[0].role -cne 'system' -or [string]$completionMessages[0].content -cne $countSystem){[void]$errors.Add('SystemMessageMismatch')}
    $countMessages=@(Get-Qwen36InteractiveProperty -Object $countBody -Name 'messages' -Default @())
    $generationMessages=@()
    if($completionMessages.Count -gt 1){$generationMessages=@($completionMessages | Select-Object -Skip 1)}
    if($countMessages.Count -ne $generationMessages.Count){[void]$errors.Add(('MessageCountMismatch: count='+$countMessages.Count+'; generation='+$generationMessages.Count))}
    $length=[Math]::Min($countMessages.Count,$generationMessages.Count)
    for($i=0;$i -lt $length;$i++){
        if([string]$countMessages[$i].role -cne [string]$generationMessages[$i].role){[void]$errors.Add(('RoleMismatchAtMessage'+$i))}
        if([string]$countMessages[$i].content -cne [string]$generationMessages[$i].content){[void]$errors.Add(('ContentMismatchAtMessage'+$i))}
    }
    if(-not (Test-Qwen36InteractiveJsonValueParity -Expected $countMessages -Actual $generationMessages)){[void]$errors.Add('CountCompletionMessagePayloadMismatch')}
    $countMaxTokens=Get-Qwen36InteractiveProperty -Object $countBody -Name 'max_tokens' -Default $null
    $completionMaxTokens=Get-Qwen36InteractiveProperty -Object $completionBody -Name 'max_tokens' -Default $null
    if(-not (Test-Qwen36InteractiveJsonInteger -Value $countMaxTokens) -or -not (Test-Qwen36InteractiveJsonInteger -Value $completionMaxTokens)){
        [void]$errors.Add('MaxTokensMismatch')
    }elseif([double]$countMaxTokens -lt 1 -or [double]$countMaxTokens -ne [double]$completionMaxTokens){
        [void]$errors.Add('MaxTokensMismatch')
    }
    $countThinkingBudget=Get-Qwen36InteractiveProperty -Object (Get-Qwen36InteractiveProperty -Object $countBody -Name 'thinking' -Default $null) -Name 'budget_tokens' -Default $null
    $completionThinkingBudget=Get-Qwen36InteractiveProperty -Object $completionBody -Name 'thinking_budget' -Default $null
    if(-not (Test-Qwen36InteractiveJsonInteger -Value $countThinkingBudget) -or -not (Test-Qwen36InteractiveJsonInteger -Value $completionThinkingBudget)){
        [void]$errors.Add('ThinkingBudgetMismatch')
    }elseif([double]$countThinkingBudget -ne [double]$completionThinkingBudget){
        [void]$errors.Add('ThinkingBudgetMismatch')
    }
    if([string](Get-Qwen36InteractiveProperty -Object (Get-Qwen36InteractiveProperty -Object $countBody -Name 'thinking' -Default $null) -Name 'type' -Default '') -cne 'enabled'){[void]$errors.Add('CountRouteThinkingNotEnabled')}
    $thinking=Get-Qwen36InteractiveProperty -Object (Get-Qwen36InteractiveProperty -Object $completionBody -Name 'chat_template_kwargs' -Default $null) -Name 'enable_thinking' -Default $false
    if($thinking -isnot [bool] -or -not [bool]$thinking){[void]$errors.Add('CompletionThinkingNotExplicitlyEnabled')}
    $templateKwargs=Get-Qwen36InteractiveProperty -Object $completionBody -Name 'chat_template_kwargs' -Default $null
    $preserveThinking=Get-Qwen36InteractiveProperty -Object $templateKwargs -Name 'preserve_thinking' -Default $null
    if($preserveThinking -isnot [bool] -or -not [bool]$preserveThinking){[void]$errors.Add('CompletionPreserveThinkingNotEnabled')}
    $templateThinkingBudget=Get-Qwen36InteractiveProperty -Object $templateKwargs -Name 'thinking_budget' -Default $null
    if(-not (Test-Qwen36InteractiveJsonInteger -Value $templateThinkingBudget)){
        [void]$errors.Add('CompletionThinkingBudgetMismatch')
    }elseif([decimal]$templateThinkingBudget -ne [decimal]$completionThinkingBudget){
        [void]$errors.Add('CompletionThinkingBudgetMismatch')
    }

    $snapshotProperty=$null
    if($null -ne $CompletionRequest){$snapshotProperty=$CompletionRequest.PSObject.Properties['SemanticProfileSnapshot']}
    $profileSnapshot=$null
    if($null -ne $SemanticProfileSnapshot){
        try{$profileSnapshot=ConvertTo-Qwen36InteractiveSemanticProfileSnapshot -Profile $SemanticProfileSnapshot}
        catch{[void]$errors.Add(('ExpectedSemanticProfileSnapshotInvalid: '+$_.Exception.Message))}
        if($null -eq $snapshotProperty){
            [void]$errors.Add('SemanticProfileSnapshotMissing')
        }else{
            try{
                $requestSnapshot=ConvertTo-Qwen36InteractiveSemanticProfileSnapshot -Profile $snapshotProperty.Value
                if([string]$requestSnapshot.PresetId -cne [string]$profileSnapshot.PresetId -or [string]$requestSnapshot.Thinking -cne [string]$profileSnapshot.Thinking){
                    [void]$errors.Add('RequestSemanticProfileSnapshotMismatch')
                }
                foreach($profileField in @('Temperature','TopP','TopK','MinP','PresencePenalty','RepetitionPenalty')){
                    if([double]$requestSnapshot.$profileField -ne [double]$profileSnapshot.$profileField){[void]$errors.Add('RequestSemanticProfileSnapshotMismatch')}
                }
            }catch{[void]$errors.Add(('RequestSemanticProfileSnapshotInvalid: '+$_.Exception.Message))}
        }
    }elseif($null -eq $snapshotProperty){
        [void]$errors.Add('SemanticProfileSnapshotMissing')
    }else{
        try{$profileSnapshot=ConvertTo-Qwen36InteractiveSemanticProfileSnapshot -Profile $snapshotProperty.Value}
        catch{[void]$errors.Add(('SemanticProfileSnapshotInvalid: '+$_.Exception.Message))}
    }
    $samplerFields=@(
        [pscustomobject]@{Body='temperature';Profile='Temperature';Error='TemperatureProfileMismatch'},
        [pscustomobject]@{Body='top_p';Profile='TopP';Error='TopPProfileMismatch'},
        [pscustomobject]@{Body='top_k';Profile='TopK';Error='TopKProfileMismatch'},
        [pscustomobject]@{Body='min_p';Profile='MinP';Error='MinPProfileMismatch'},
        [pscustomobject]@{Body='presence_penalty';Profile='PresencePenalty';Error='PresencePenaltyProfileMismatch'},
        [pscustomobject]@{Body='repeat_penalty';Profile='RepetitionPenalty';Error='RepeatPenaltyProfileMismatch'}
    )
    if($null -ne $profileSnapshot){
        foreach($field in $samplerFields){
            $actual=Get-Qwen36InteractiveProperty -Object $completionBody -Name $field.Body -Default $null
            if($null -eq $actual -or $actual -isnot [System.ValueType] -or $actual -is [bool] -or [double]$actual -ne [double]$profileSnapshot.($field.Profile)){[void]$errors.Add([string]$field.Error)}
        }
    }
    $frequencyPenalty=Get-Qwen36InteractiveProperty -Object $completionBody -Name 'frequency_penalty' -Default $null
    if($null -eq $frequencyPenalty -or $frequencyPenalty -isnot [System.ValueType] -or $frequencyPenalty -is [bool] -or [double]$frequencyPenalty -ne 0){[void]$errors.Add('FrequencyPenaltyBackendConstantMismatch')}
    $completionStream=Get-Qwen36InteractiveProperty -Object $completionBody -Name 'stream' -Default $null
    if($completionStream -isnot [bool] -or -not [bool]$completionStream){[void]$errors.Add('CompletionStreamNotEnabled')}
    try{
        $serializedBody=ConvertFrom-Json -InputObject ([string](Get-Qwen36InteractiveProperty -Object $CompletionRequest -Name 'RequestJson' -Default '')) -ErrorAction Stop
        if(-not (Test-Qwen36InteractiveJsonValueParity -Expected $completionBody -Actual $serializedBody)){[void]$errors.Add('SerializedCompletionPayloadMismatch')}
        if($null -ne $profileSnapshot){
            foreach($field in $samplerFields){
                $serializedValue=Get-Qwen36InteractiveProperty -Object $serializedBody -Name $field.Body -Default $null
                if($null -eq $serializedValue -or $serializedValue -isnot [System.ValueType] -or $serializedValue -is [bool] -or [double]$serializedValue -ne [double]$profileSnapshot.($field.Profile)){
                    [void]$errors.Add(('Serialized'+$field.Error))
                }
            }
        }
        $serializedFrequencyPenalty=Get-Qwen36InteractiveProperty -Object $serializedBody -Name 'frequency_penalty' -Default $null
        if($null -eq $serializedFrequencyPenalty -or $serializedFrequencyPenalty -isnot [System.ValueType] -or $serializedFrequencyPenalty -is [bool] -or [double]$serializedFrequencyPenalty -ne 0){[void]$errors.Add('SerializedFrequencyPenaltyBackendConstantMismatch')}
        $serializedStream=Get-Qwen36InteractiveProperty -Object $serializedBody -Name 'stream' -Default $null
        if($serializedStream -isnot [bool] -or -not [bool]$serializedStream){[void]$errors.Add('SerializedCompletionStreamNotEnabled')}
    }catch{[void]$errors.Add('CompletionRequestJsonInvalid')}
    return [pscustomobject]@{Passed=($errors.Count -eq 0);Errors=@($errors.ToArray());CountMessageCount=$countMessages.Count;CompletionMessageCount=$generationMessages.Count;SemanticProfilePresetId=$(if($null -ne $profileSnapshot){[string]$profileSnapshot.PresetId}else{''})}
}

$script:LocalAIRpgDefaultCompletionTokens = 16384

function Get-LocalAIRpgResponseBudget {
    param(
        [Parameter(Mandatory=$true)][int]$InputTokens,
        [int]$MaxTokens=$script:LocalAIRpgDefaultCompletionTokens,
        [Parameter(Mandatory=$true)][int]$ContextTokens,
        [int]$TemplateReserveTokens=384,
        [int]$SafetyMarginTokens=192,
        [int]$MinimumVisibleTokens=1024,
        [int]$RequestedThinkingBudgetTokens=0
    )
    if($InputTokens -lt 1 -or $ContextTokens -lt 1 -or $MaxTokens -lt 1 -or $TemplateReserveTokens -ne 384 -or $SafetyMarginTokens -ne 192 -or $MinimumVisibleTokens -lt 1 -or $RequestedThinkingBudgetTokens -lt 0){
        throw 'Invalid shared RPG response-budget contract.'
    }
    $available=$ContextTokens-$InputTokens-$TemplateReserveTokens-$SafetyMarginTokens
    $fits=($available -ge $MinimumVisibleTokens -and $MaxTokens -ge $MinimumVisibleTokens)
    $effective=if($fits){[Math]::Min($MaxTokens,$available)}else{0}
    $thinking=if($fits){[Math]::Min($RequestedThinkingBudgetTokens,[Math]::Max(0,$effective-$MinimumVisibleTokens))}else{0}
    $visible=if($fits){$effective-$thinking}else{0}
    $required=$InputTokens+$effective+$TemplateReserveTokens+$SafetyMarginTokens
    if(-not $fits){$required=$InputTokens+$MinimumVisibleTokens+$TemplateReserveTokens+$SafetyMarginTokens}
    return [pscustomobject]@{
        InputTokens=$InputTokens
        RequestedOutputTokens=$MaxTokens
        EffectiveOutputTokens=$effective
        ThinkingBudgetTokens=$thinking
        MinimumVisibleTokens=$MinimumVisibleTokens
        VisibleResponseAllowanceTokens=$visible
        TemplateReserveTokens=$TemplateReserveTokens
        SafetyMarginTokens=$SafetyMarginTokens
        RequiredTokens=$required
        ContextTokens=$ContextTokens
        AvailableOutputTokens=[Math]::Max(0,$available)
        RemainingTokens=($ContextTokens-$required)
        Fits=$fits
    }
}

function Get-Qwen36InteractiveContextBudget {
    param(
        [Parameter(Mandatory=$true)][int]$InputTokens,
        [int]$MaxTokens=$script:Qwen36InteractiveMaxTokens,
        [int]$ContextTokens=$script:Qwen36InteractiveContextTokens,
        [int]$TemplateReserveTokens=$script:Qwen36InteractiveTemplateReserve,
        [int]$SafetyMarginTokens=$script:Qwen36InteractiveSafetyMargin,
        [int]$MinimumVisibleTokens=$script:Qwen36InteractiveMinimumVisibleTokens,
        [int]$RequestedThinkingBudgetTokens=$script:Qwen36InteractiveThinkingBudgetTokens
    )
    [void](Get-Qwen36ContextProfile -ContextTokens $ContextTokens)
    return Get-LocalAIRpgResponseBudget -InputTokens $InputTokens -MaxTokens $MaxTokens -ContextTokens $ContextTokens -TemplateReserveTokens $TemplateReserveTokens -SafetyMarginTokens $SafetyMarginTokens -MinimumVisibleTokens $MinimumVisibleTokens -RequestedThinkingBudgetTokens $RequestedThinkingBudgetTokens
}

function Assert-Qwen36InteractiveRuntime {
    param([Parameter(Mandatory=$true)][string]$StatePath,[scriptblock]$ApiInvoker=$null,[scriptblock]$OwnershipValidator=$null,[string]$AcceptedSmokeRunId='')
    if(-not(Test-Path -LiteralPath $StatePath -PathType Leaf)){throw 'Qwen3.6 RustingStrata 1.8.9 is not started. Return to the Qwen menu and use the existing 1.8.9 start option first.'}
    $state=Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8|ConvertFrom-Json
    $contextTokens=4096
    if($null -ne $state.PSObject.Properties['ContextTokens']){$contextTokens=[int]$state.ContextTokens}
    $profile=Get-Qwen36ContextProfile -ContextTokens $contextTokens
    if([string]$state.Status -cne 'Running' -or [string]$state.RuntimeId -cne 'RustingStrata-1.8.9-Vulkan' -or [string]$state.ApiModelId -cne 'Qwen3.6-35B-A3B-UD-Q2_K_XL'){throw 'Saved Qwen lifecycle state does not identify the approved running RustingStrata 1.8.9 / Qwen3.6 route.'}
    if($null -ne $state.PSObject.Properties['ContextProfileId'] -and [string]$state.ContextProfileId -cne [string]$profile.Id){throw 'Saved Qwen lifecycle context profile ID and context token count disagree.'}
    if([string]::IsNullOrWhiteSpace($AcceptedSmokeRunId)){
        if(-not (Get-Command Get-Qwen36AcceptedTechnicalSmokeRunId -ErrorAction SilentlyContinue)){throw 'Accepted Qwen technical smoke identity provider is unavailable.'}
        $AcceptedSmokeRunId=Get-Qwen36AcceptedTechnicalSmokeRunId
    }
    if([string]$state.SmokeStatus -cne 'Passed' -or -not [bool]$state.SmokeEvidenceReused -or [string]$state.SmokeEvidenceRunId -cne $AcceptedSmokeRunId){throw 'The server state does not prove reuse of the accepted Qwen3.6 1.8.9 technical smoke record.'}
    if($null -ne $OwnershipValidator){$owner=& $OwnershipValidator -State $state}else{$owner=Get-Qwen36Ownership -State $state}
    if(-not $owner.Exists -or -not $owner.Owned){throw ('Qwen runtime process ownership check failed: '+[string]$owner.Reason)}
    if($null -ne $ApiInvoker){$health=& $ApiInvoker -Uri ([string]$state.ApiBaseUri+'/health') -Method Get -TimeoutSec 5}else{$health=Invoke-RestMethod -Uri ([string]$state.ApiBaseUri+'/health') -Method Get -TimeoutSec 5}
    if([string]$health.status -cne 'ok'){throw 'Qwen runtime /health did not report status=ok.'}
    if($null -ne $ApiInvoker){$models=& $ApiInvoker -Uri ([string]$state.ApiBaseUri+'/v1/models') -Method Get -TimeoutSec 15}else{$models=Invoke-RestMethod -Uri ([string]$state.ApiBaseUri+'/v1/models') -Method Get -TimeoutSec 15}
    $items=@($models.data)
    if($items.Count -ne 1 -or [string]$items[0].id -cne 'Qwen3.6-35B-A3B-UD-Q2_K_XL'){throw 'Qwen runtime API model identity mismatch.'}
    if($null -ne $ApiInvoker){$props=& $ApiInvoker -Uri ([string]$state.ApiBaseUri+'/props') -Method Get -TimeoutSec 15}else{$props=Invoke-RestMethod -Uri ([string]$state.ApiBaseUri+'/props') -Method Get -TimeoutSec 15}
    $propsSettings=Get-Qwen36InteractiveProperty -Object $props -Name 'default_generation_settings' -Default $null
    $propsContext=[int](Get-Qwen36InteractiveProperty -Object $propsSettings -Name 'n_ctx' -Default 0)
    $propsSlots=[int](Get-Qwen36InteractiveProperty -Object $props -Name 'total_slots' -Default 0)
    if($propsContext -ne $contextTokens -or $propsSlots -ne 1){throw ('Qwen runtime /props mismatch: expected context '+$contextTokens+' and one API slot; actual context '+$propsContext+' and slots '+$propsSlots+'.')}
    if($null -ne $state.PSObject.Properties['ApiContextTokens'] -and [int]$state.ApiContextTokens -ne $contextTokens){throw 'Saved Qwen lifecycle ApiContextTokens differs from the selected startup profile.'}
    return [pscustomobject]@{State=$state;ApiBaseUri=([string]$state.ApiBaseUri);ApiModelId=[string]$items[0].id;ContextTokens=$contextTokens;ContextProfileId=[string]$profile.Id;Slots=1}
}

function Get-Qwen36InputTokenCount {
    param([Parameter(Mandatory=$true)][string]$ApiBaseUri,[Parameter(Mandatory=$true)]$CountRequest)
    $response=Invoke-RestMethod -Uri ($ApiBaseUri+'/v1/messages/count_tokens') -Method Post -ContentType 'application/json' -Body $CountRequest.RequestJson -TimeoutSec 60
    $tokens=Get-Qwen36InteractiveProperty -Object $response -Name 'input_tokens' -Default $null
    if($tokens -isnot [int] -and $tokens -isnot [long]){throw 'RustingStrata /v1/messages/count_tokens omitted an integer input_tokens value.'}
    if([int]$tokens -lt 1){throw 'RustingStrata /v1/messages/count_tokens returned an invalid input_tokens count.'}
    return [int]$tokens
}

function Invoke-Qwen36InteractiveHttpRequest {
    param([Parameter(Mandatory=$true)][string]$Uri,[Parameter(Mandatory=$true)][byte[]]$RequestBytes,[int]$TimeoutSeconds=3600,[scriptblock]$OnBytesCommitted)
    $request=[System.Net.HttpWebRequest]::Create($Uri)
    $request.Method='POST';$request.ContentType='application/json; charset=utf-8';$request.Accept='application/json'
    $request.UserAgent='LocalAI-Experimental-Qwen36-Chat/1';$request.Timeout=$TimeoutSeconds*1000;$request.ReadWriteTimeout=$TimeoutSeconds*1000
    $request.AllowAutoRedirect=$false;$request.Proxy=$null;$request.ContentLength=[Int64]$RequestBytes.Length
    $stream=$null;$response=$null
    try{
        $stream=$request.GetRequestStream()
        $stream.Write($RequestBytes,0,$RequestBytes.Length);$stream.Flush()
        if($null -ne $OnBytesCommitted){& $OnBytesCommitted -ByteCount $RequestBytes.Length}
        $stream.Dispose();$stream=$null
        $response=[System.Net.HttpWebResponse]$request.GetResponse()
        $reader=New-Object System.IO.StreamReader($response.GetResponseStream(),[System.Text.Encoding]::UTF8,$true)
        try{$body=$reader.ReadToEnd()}finally{$reader.Dispose()}
        $status=[int]$response.StatusCode
        return [pscustomobject]@{HttpStatus=$status;Body=$body;Sha256=(Get-Qwen36Sha256Text -Text $body);Headers=$response.Headers}
    } catch [System.Net.WebException] {
        if($null -ne $_.Exception.Response){
            $errorResponse=[System.Net.HttpWebResponse]$_.Exception.Response
            $status=[int]$errorResponse.StatusCode;$headers=$errorResponse.Headers
            $reader=New-Object System.IO.StreamReader($errorResponse.GetResponseStream(),[System.Text.Encoding]::UTF8,$true)
            try{$body=$reader.ReadToEnd()}finally{$reader.Dispose();$errorResponse.Dispose()}
            return [pscustomobject]@{HttpStatus=$status;Body=$body;Sha256=(Get-Qwen36Sha256Text -Text $body);Headers=$headers;IsHttpError=$true}
        }
        throw
    } finally {
        if($null -ne $stream){try{$stream.Dispose()}catch{}}
        if($null -ne $response){try{$response.Dispose()}catch{}}
    }
}

function Get-Qwen36InteractiveProgressPresentation {
    param($ProgressState,[double]$ElapsedSeconds=0)
    $stageProperty=$ProgressState.PSObject.Properties['Stage']
    $elapsedProperty=$ProgressState.PSObject.Properties['ElapsedSeconds']
    $reportedElapsed=if($null -ne $elapsedProperty -and [double]$elapsedProperty.Value -gt 0){[double]$elapsedProperty.Value}else{[double]$ElapsedSeconds}
    $stage=if($null -ne $stageProperty){[string]$stageProperty.Value}else{'Working'}
    $status=$stage+' | elapsed '+([TimeSpan]::FromSeconds([Math]::Max(0,$reportedElapsed)).ToString('c'))
    $percent=$null
    $prefillProperty=$ProgressState.PSObject.Properties['Prefill']
    if($null -ne $prefillProperty -and $null -ne $prefillProperty.Value){
        $prefill=$prefillProperty.Value
        $percentProperty=$prefill.PSObject.Properties['PrefillPercent']
        if($null -ne $percentProperty){
            $percent=[Math]::Min(100,[Math]::Max(0,[int]$percentProperty.Value))
            $processedProperty=$prefill.PSObject.Properties['PromptTokensProcessed']
            $promptProperty=$prefill.PSObject.Properties['PromptTokens']
            if($null -ne $processedProperty -and $null -ne $promptProperty){
                $status+=' | prefill '+[int]$processedProperty.Value+'/'+[int]$promptProperty.Value
            }
        }
    }
    if($null -eq $percent){
        $generatedProperty=$ProgressState.PSObject.Properties['GeneratedCharacters']
        if($null -ne $generatedProperty){$status+=' | visible chars '+[int]$generatedProperty.Value}
    }
    return [pscustomobject]@{Status=$status;HasPercent=($null -ne $percent);PercentComplete=$percent}
}

function Get-Qwen36InteractivePrefillProgress {
    param($Slots)
    $slotItems=@($Slots)
    if($slotItems.Count -lt 1){return $null}
    $nPrompt=[int](Get-Qwen36InteractiveProperty -Object $slotItems[0] -Name 'n_prompt_tokens' -Default 0)
    $nProcessed=[int](Get-Qwen36InteractiveProperty -Object $slotItems[0] -Name 'n_prompt_tokens_processed' -Default 0)
    if($nPrompt -lt 1 -or $nProcessed -lt 0){return $null}
    $percent=[Math]::Min(100,[Math]::Max(0,[int](100.0*$nProcessed/$nPrompt)))
    return [pscustomobject]@{PromptTokens=$nPrompt;PromptTokensProcessed=$nProcessed;PrefillPercent=$percent}
}

function Test-Qwen36InteractiveHasProperty {
    param($Object,[string]$Name)
    if($null -eq $Object){return $false}
    if($Object -is [System.Collections.IDictionary]){return $Object.Contains($Name)}
    return ($null -ne $Object.PSObject.Properties[$Name])
}

function New-Qwen36InteractiveStreamAccumulator {
    return [pscustomobject]@{
        VisibleContent=(New-Object System.Text.StringBuilder)
        ReasoningContent=(New-Object System.Text.StringBuilder)
        FinishReason=''
        FinishReasonConflict=$false
        ConflictingFinishReasons=(New-Object System.Collections.ArrayList)
        DoneReceived=$false
        Usage=$null
        Timings=$null
    }
}

function Add-Qwen36InteractiveStreamChunk {
    param([Parameter(Mandatory=$true)]$Accumulator,[Parameter(Mandatory=$true)]$Chunk)
    $chunkUsage=Get-Qwen36InteractiveProperty -Object $Chunk -Name 'usage' -Default $null
    if($null -ne $chunkUsage){$Accumulator.Usage=$chunkUsage}
    $chunkTimings=Get-Qwen36InteractiveProperty -Object $Chunk -Name 'timings' -Default $null
    if($null -ne $chunkTimings){$Accumulator.Timings=$chunkTimings}
    foreach($choice in @(Get-Qwen36InteractiveProperty -Object $Chunk -Name 'choices' -Default @())){
        $delta=Get-Qwen36InteractiveProperty -Object $choice -Name 'delta' -Default $null
        if($null -ne $delta){
            $visibleDelta=[string](Get-Qwen36InteractiveProperty -Object $delta -Name 'content' -Default '')
            $reasoningDelta=[string](Get-Qwen36InteractiveProperty -Object $delta -Name 'reasoning_content' -Default '')
            if(-not [string]::IsNullOrEmpty($visibleDelta)){[void]$Accumulator.VisibleContent.Append($visibleDelta)}
            if(-not [string]::IsNullOrEmpty($reasoningDelta)){[void]$Accumulator.ReasoningContent.Append($reasoningDelta)}
        }
        $candidateFinish=[string](Get-Qwen36InteractiveProperty -Object $choice -Name 'finish_reason' -Default '')
        if(-not [string]::IsNullOrWhiteSpace($candidateFinish)){
            if([string]::IsNullOrWhiteSpace([string]$Accumulator.FinishReason)){
                $Accumulator.FinishReason=$candidateFinish
            }elseif([string]$Accumulator.FinishReason -cne $candidateFinish){
                $Accumulator.FinishReasonConflict=$true
                if(-not @($Accumulator.ConflictingFinishReasons|Where-Object{[string]$_ -ceq $candidateFinish}).Count){[void]$Accumulator.ConflictingFinishReasons.Add($candidateFinish)}
            }
        }
    }
    return [pscustomobject]@{
        GeneratedCharacters=$Accumulator.VisibleContent.Length
        ReasoningCharacters=$Accumulator.ReasoningContent.Length
        HasVisibleContent=($Accumulator.VisibleContent.Length -gt 0)
        FinishReason=$Accumulator.FinishReason
        FinishReasonConflict=[bool]$Accumulator.FinishReasonConflict
    }
}

function Get-Qwen36InteractiveStreamCompleteness {
    param([Parameter(Mandatory=$true)]$Accumulator)
    if([bool]$Accumulator.FinishReasonConflict){
        return [pscustomobject]@{Complete=$false;Reason='ConflictingFinishReasons';FinishReason=[string]$Accumulator.FinishReason;ConflictingFinishReasons=@($Accumulator.ConflictingFinishReasons.ToArray())}
    }
    if(-not [bool]$Accumulator.DoneReceived){
        return [pscustomobject]@{Complete=$false;Reason='MissingDoneSentinel';FinishReason=[string]$Accumulator.FinishReason}
    }
    if([string]$Accumulator.FinishReason -cne 'stop'){
        $reason=if([string]$Accumulator.FinishReason -ceq 'length'){'CompletionLimitReached'}else{'UnexpectedFinishReason'}
        return [pscustomobject]@{Complete=$false;Reason=$reason;FinishReason=[string]$Accumulator.FinishReason}
    }
    return [pscustomobject]@{Complete=$true;Reason='Complete';FinishReason=[string]$Accumulator.FinishReason}
}

function Read-Qwen36InteractiveStreamingResponse {
    param(
        [Parameter(Mandatory=$true)][System.IO.TextReader]$Reader,
        [string]$ContentType='',
        [scriptblock]$ProgressCallback=$null,
        [string]$ApiBaseUri='',
        [System.Diagnostics.Stopwatch]$Watch=$null
    )
    $mediaType=([string]$ContentType -split ';',2)[0].Trim().ToLowerInvariant()
    if($mediaType -cne 'text/event-stream'){
        $raw=$Reader.ReadToEnd()
        return [pscustomobject]@{
            Body=$raw
            Streamed=$false
            StreamComplete=$false
            StreamCompletenessReason='UnexpectedNonSseResponse'
            StreamDoneReceived=$false
        }
    }
    $accumulator=New-Qwen36InteractiveStreamAccumulator
    $eventData=New-Object System.Text.StringBuilder
    $firstVisibleToken=$false
    $lastSlotPoll=[DateTime]::MinValue
    $doneLineSeen=$false
    $frameError=''
    while($true){
        try{$readTask=$Reader.ReadLineAsync()}catch{$frameError='StreamReadFailure';break}
        while($true){
            try{$readComplete=$readTask.Wait(500)}catch{$frameError='StreamReadFailure';break}
            if($readComplete){break}
            $slotProgress=$null
            if(-not [string]::IsNullOrWhiteSpace($ApiBaseUri) -and (([DateTime]::UtcNow-$lastSlotPoll).TotalSeconds -ge 2)){
                $lastSlotPoll=[DateTime]::UtcNow
                try{
                    $slots=Invoke-RestMethod -Uri ($ApiBaseUri.TrimEnd('/')+'/slots') -Method Get -TimeoutSec 1
                    $slotProgress=Get-Qwen36InteractivePrefillProgress -Slots $slots
                }catch{}
            }
            if($null -ne $ProgressCallback){
                $elapsed=if($null -ne $Watch){$Watch.Elapsed.TotalSeconds}else{0}
                $stage=if($firstVisibleToken){'Generating response'}else{'Prompt prefill / waiting for first visible token'}
                & $ProgressCallback ([pscustomobject]@{Stage=$stage;ElapsedSeconds=$elapsed;GeneratedCharacters=$accumulator.VisibleContent.Length;Prefill=$slotProgress})
            }
        }
        if(-not [string]::IsNullOrWhiteSpace($frameError)){break}
        try{$line=$readTask.GetAwaiter().GetResult()}catch{$frameError='StreamReadFailure';break}
        if($null -eq $line){break}
        if([string]::IsNullOrWhiteSpace($line)){
            if($doneLineSeen){
                $accumulator.DoneReceived=$true
                break
            }
            if($eventData.Length -gt 0){
                $frameText=$eventData.ToString()
                [void]$eventData.Clear()
                try{
                    if([string]::IsNullOrWhiteSpace($frameText)){throw 'SSE data frame is empty.'}
                    $chunk=ConvertFrom-Json -InputObject $frameText -ErrorAction Stop
                    $chunkState=Add-Qwen36InteractiveStreamChunk -Accumulator $accumulator -Chunk $chunk
                    if($chunkState.HasVisibleContent){$firstVisibleToken=$true}
                }catch{
                    $frameError='MalformedDataFrame'
                    break
                }
            }
            continue
        }
        if($doneLineSeen){
            $frameError='MalformedDoneSentinelFrame'
            break
        }
        if($line.StartsWith(':')){continue}
        if($line.StartsWith('event:') -or $line.StartsWith('id:') -or $line.StartsWith('retry:')){continue}
        if(-not $line.StartsWith('data:')){
            $frameError='MalformedSseFrame'
            break
        }
        $data=$line.Substring(5)
        if($data.StartsWith(' ')){$data=$data.Substring(1)}
        if($data -ceq '[DONE]'){
            if($eventData.Length -gt 0){
                $frameError='TruncatedSseFrame'
                break
            }
            $doneLineSeen=$true
            continue
        }
        if($eventData.Length -gt 0){[void]$eventData.Append([char]10)}
        [void]$eventData.Append($data)
    }
    if($eventData.Length -gt 0 -and [string]::IsNullOrWhiteSpace($frameError)){$frameError='TruncatedSseFrame'}
    if($doneLineSeen -and -not $accumulator.DoneReceived -and [string]::IsNullOrWhiteSpace($frameError)){$frameError='TruncatedDoneSentinel'}
    $completeness=Get-Qwen36InteractiveStreamCompleteness -Accumulator $accumulator
    if(-not [string]::IsNullOrWhiteSpace($frameError)){
        $completeness=[pscustomobject]@{Complete=$false;Reason=$frameError;FinishReason=[string]$accumulator.FinishReason}
    }
    $body=ConvertTo-Qwen36InteractiveStreamResponse -Accumulator $accumulator
    return [pscustomobject]@{
        Body=$body
        Streamed=$true
        StreamComplete=[bool]$completeness.Complete
        StreamCompletenessReason=[string]$completeness.Reason
        StreamDoneReceived=[bool]$accumulator.DoneReceived
    }
}

function ConvertTo-Qwen36InteractiveStreamResponse {
    param([Parameter(Mandatory=$true)]$Accumulator)
    $message=[ordered]@{role='assistant';content=$Accumulator.VisibleContent.ToString()}
    if($Accumulator.ReasoningContent.Length -gt 0){$message.reasoning_content=$Accumulator.ReasoningContent.ToString()}
    $payload=[ordered]@{choices=@([ordered]@{index=0;message=$message;finish_reason=$Accumulator.FinishReason})}
    if($null -ne $Accumulator.Usage){$payload.usage=$Accumulator.Usage}
    if($null -ne $Accumulator.Timings){$payload.timings=$Accumulator.Timings}
    return (ConvertTo-Json -InputObject $payload -Depth 30 -Compress)
}

function Invoke-Qwen36InteractiveStreamingHttpRequest {
    param(
        [Parameter(Mandatory=$true)][string]$Uri,
        [Parameter(Mandatory=$true)][byte[]]$RequestBytes,
        [int]$TimeoutSeconds=3600,
        [scriptblock]$OnBytesCommitted=$null,
        [scriptblock]$ProgressCallback=$null,
        [string]$ApiBaseUri=''
    )
    $request=[System.Net.HttpWebRequest]::Create($Uri)
    $request.Method='POST'
    $request.ContentType='application/json; charset=utf-8'
    $request.Accept='text/event-stream'
    $request.UserAgent='LocalAI-Qwen36-RPG/1'
    $request.Timeout=$TimeoutSeconds*1000
    $request.ReadWriteTimeout=$TimeoutSeconds*1000
    $request.AllowAutoRedirect=$false
    $request.Proxy=$null
    $request.ContentLength=[Int64]$RequestBytes.Length
    $stream=$null;$response=$null;$reader=$null
    $watch=[System.Diagnostics.Stopwatch]::StartNew()
    $httpStatus=0
    try{
        $stream=$request.GetRequestStream()
        $stream.Write($RequestBytes,0,$RequestBytes.Length)
        $stream.Flush()
        if($null -ne $OnBytesCommitted){& $OnBytesCommitted -ByteCount $RequestBytes.Length}
        $stream.Dispose();$stream=$null
        $response=[System.Net.HttpWebResponse]$request.GetResponse()
        $httpStatus=[int]$response.StatusCode
        $reader=New-Object System.IO.StreamReader($response.GetResponseStream(),[System.Text.Encoding]::UTF8,$true)
        $streamResult=Read-Qwen36InteractiveStreamingResponse -Reader $reader -ContentType ([string]$response.ContentType) -ProgressCallback $ProgressCallback -ApiBaseUri $ApiBaseUri -Watch $watch
        return [pscustomobject]@{HttpStatus=$httpStatus;Body=$streamResult.Body;Sha256=(Get-Qwen36Sha256Text -Text ([string]$streamResult.Body));Headers=$response.Headers;Streamed=[bool]$streamResult.Streamed;StreamComplete=[bool]$streamResult.StreamComplete;StreamCompletenessReason=[string]$streamResult.StreamCompletenessReason;StreamDoneReceived=[bool]$streamResult.StreamDoneReceived;ElapsedSeconds=$watch.Elapsed.TotalSeconds}
    } catch [System.Net.WebException] {
        if($null -ne $_.Exception.Response){
            $errorResponse=[System.Net.HttpWebResponse]$_.Exception.Response
            $status=[int]$errorResponse.StatusCode;$headers=$errorResponse.Headers
            $errorReader=New-Object System.IO.StreamReader($errorResponse.GetResponseStream(),[System.Text.Encoding]::UTF8,$true)
            try{$body=$errorReader.ReadToEnd()}finally{$errorReader.Dispose();$errorResponse.Dispose()}
            return [pscustomobject]@{HttpStatus=$status;Body=$body;Sha256=(Get-Qwen36Sha256Text -Text $body);Headers=$headers;IsHttpError=$true;Streamed=$false}
        }
        throw
    } finally {
        if($null -ne $reader){try{$reader.Dispose()}catch{}}
        if($null -ne $stream){try{$stream.Dispose()}catch{}}
        if($null -ne $response){try{$response.Dispose()}catch{}}
    }
}

function Get-Qwen36VerifiedPendingUnknownOutcomeReadback {
    param([Parameter(Mandatory=$true)][string]$ConversationId,[Parameter(Mandatory=$true)][string]$RequestId,[string]$BasePath='')
    $paths=Get-Qwen36LeasePaths -BasePath $BasePath
    $mutex=[System.Threading.Mutex]::new($false,$paths.MutexName)
    $owns=$false
    try{
        try{$owns=$mutex.WaitOne(0)}catch [System.Threading.AbandonedMutexException]{$owns=$true}
        if(-not $owns){throw 'Cannot verify Phase A while another participating interactive client owns the generation lane.'}
        $conversation=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
        if([string]$conversation.Metadata.Status -cne 'OutcomeUnknown' -or
           [string]$conversation.Metadata.LastRequestId -cne $RequestId){
            throw 'Phase A read-back does not identify the exact prior conversation as OutcomeUnknown.'
        }
        $unknown=@($conversation.Events|Where-Object{
            $_.EventType -eq 'RequestOutcomeUnknown' -and [string]$_.Data.RequestId -ceq $RequestId
        })
        if($unknown.Count -ne 1){throw 'Phase A read-back requires exactly one matching RequestOutcomeUnknown conversation event.'}
        $history=Get-Qwen36ConversationRequestStatusHistory -Conversation $conversation -RequestId $RequestId
        $unknownStatus=@($history.Events|Where-Object{[string]$_.Data.Status -ceq 'OutcomeUnknown'})
        if($history.RequestPendingEvents.Count -ne 1 -or $unknownStatus.Count -ne 1 -or $history.ActiveEvents.Count -ne 0 -or
           [int]$history.RequestPendingEvents[0].Sequence -ge [int]$unknownStatus[0].Sequence){
            throw 'Phase A read-back lacks the exact ordered Pending -> OutcomeUnknown status history.'
        }
        $identity=Get-Qwen36UnknownOutcomeIdentityEvidence -RequestId $RequestId -ConversationId $ConversationId -BasePath $BasePath
        if([bool]$identity.IsHistorical -or
           [string]$identity.Active.Status -cne 'OutcomeUnknown' -or
           [string]$identity.Active.RequestId -cne $RequestId -or
           [string]$identity.Active.ConversationId -cne $ConversationId){
            throw 'Phase A read-back does not prove that the exact unknown request still owns the blocked global lane.'
        }
        if($null -ne $identity.GlobalAcknowledgement -or $null -ne $identity.ConversationAcknowledgement){
            throw 'Phase A read-back found acknowledgement evidence; this request must be handled as Phase B instead.'
        }
        $archivePath=Join-Path $paths.ArchivePath ($RequestId+'.unknown.json')
        [void](Assert-Qwen36UnknownLeaseArchiveIdentity -ArchivePath $archivePath -Active $identity.Active)
        return $conversation
    }finally{
        if($owns){try{$mutex.ReleaseMutex()}catch{}}
        $mutex.Dispose()
    }
}

function Complete-Qwen36ConversationPendingRequestWithoutLease {
    param([Parameter(Mandatory=$true)][string]$ConversationId,[Parameter(Mandatory=$true)][string]$RequestId,[string]$UserText='',[string]$BasePath='')
    $paths=Get-Qwen36LeasePaths -BasePath $BasePath
    $mutex=[System.Threading.Mutex]::new($false,$paths.MutexName)
    $owns=$false
    try{
        try{$owns=$mutex.WaitOne(0)}catch [System.Threading.AbandonedMutexException]{$owns=$true}
        if(-not $owns){throw 'Cannot classify the caller request while another participating client owns the generation mutex.'}
        # Phase B may have freed the previous request, but a new client could
        # acquire the lane before this caller request is classified. Fence this
        # local no-dispatch transition and require active.json still be Free.
        $active=Get-Qwen36LeaseActive -BasePath $BasePath
        if([string]$active.Status -cne 'Free'){
            throw ('A different request acquired the global generation lane before this caller request could be classified: '+[string]$active.Status)
        }
        $conversation=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
        if([string]$conversation.Metadata.Status -cne 'RequestPending' -or [string]$conversation.Metadata.LastRequestId -cne $RequestId){
            throw 'A foreign acknowledgement cannot classify a caller whose exact prepared request is no longer Pending.'
        }
        $prepared=@($conversation.Events|Where-Object{$_.EventType -eq 'RequestPrepared' -and [string]$_.Data.RequestId -ceq $RequestId})
        if($prepared.Count -ne 1){throw 'The caller request requires exactly one matching RequestPrepared event.'}
        if([string]$prepared[0].Data.RequestSha256 -notmatch '^[0-9a-fA-F]{64}$'){
            throw 'The caller request does not have one canonical prepared-payload SHA-256; no pre-dispatch classification was made.'
        }
        $localTerminal=@($conversation.Events|Where-Object{
            $rid=if($null -ne $_.Data.PSObject.Properties['RequestId']){[string]$_.Data.RequestId}else{''}
            $rid -ceq $RequestId -and $_.EventType -in @('RequestResponseReceived','RequestTerminalFailure','RequestOutcomeUnknown','RequestPreflightFailed')
        })
        if($localTerminal.Count -gt 0){throw 'The caller request has local terminal or unknown evidence; it cannot be reclassified as a foreign-blocked pre-dispatch request.'}
        $history=Get-Qwen36ConversationRequestStatusHistory -Conversation $conversation -RequestId $RequestId
        if($history.RequestPendingEvents.Count -ne 1 -or [int]$prepared[0].Sequence -ge [int]$history.RequestPendingEvents[0].Sequence -or
           $history.ActiveEvents.Count -ne 0 -or @($history.Events|Where-Object{[string]$_.Data.Status -ceq 'OutcomeUnknown'}).Count -ne 0){
            throw 'The caller request does not have a unique ordered Pending-only status history.'
        }
        $leaseEvents=@(Read-Qwen36EventLog -Path $paths.EventsPath)
        $forRequest=@($leaseEvents|Where-Object{
            $rid=if($null -ne $_.Data.PSObject.Properties['RequestId']){[string]$_.Data.RequestId}else{''}
            $rid -ceq $RequestId
        })
        $acquired=@($forRequest|Where-Object{$_.EventType -eq 'InteractiveLeaseAcquired'})
        $dispatch=@($forRequest|Where-Object{$_.EventType -eq 'InteractiveDispatchStarted'})
        $bytes=@($forRequest|Where-Object{$_.EventType -eq 'InteractiveRequestBytesCommitted'})
        $unknown=@($forRequest|Where-Object{$_.EventType -in @('InteractiveOutcomeUnknown','LeaseOutcomeUnknownAfterOwnerExit','UnknownOutcomeAcknowledgedWithoutRetry')})
        $globalRejected=@($forRequest|Where-Object{$_.EventType -eq 'LeaseRejectedBeforeDispatch'})
        if($acquired.Count -ne 0 -or $dispatch.Count -ne 0 -or $bytes.Count -ne 0 -or $unknown.Count -ne 0 -or $globalRejected.Count -ne 0){
            throw 'The caller request has acquisition, dispatch, committed-byte or terminal lease evidence; foreign recovery cannot classify it as unadmitted.'
        }
        $conversationRejected=@($conversation.Events|Where-Object{
            $_.EventType -eq 'RequestRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $RequestId
        })
        if($conversationRejected.Count -gt 1){throw 'The caller request has duplicate pre-dispatch rejection events.'}
        if($conversationRejected.Count -eq 0){
            [void](Add-Qwen36ConversationEvent -ConversationId $ConversationId -EventType 'RequestRejectedBeforeDispatch' -Data ([ordered]@{
                RequestId=$RequestId;UserText=$UserText
                Reason='A different conversation held the global generation lane. This request has no acquisition, dispatch or committed request-byte evidence and was not replayed.'
                NoAutomaticRetry=$true
            }) -BasePath $BasePath)
        }
        $conversation=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
        $verifiedRejectionBeforeStatus=@($conversation.Events|Where-Object{
            $_.EventType -eq 'RequestRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $RequestId
        })
        if($verifiedRejectionBeforeStatus.Count -ne 1 -or
           [int]$verifiedRejectionBeforeStatus[0].Sequence -le [int]$history.RequestPendingEvents[0].Sequence){
            throw 'The exact caller pre-dispatch rejection must be unique and follow its RequestPending status before Active is written.'
        }
        Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'Active' -Reason 'The caller request was proven not admitted or dispatched while a prior global acknowledgement was finalized. It was not replayed.' -RequestId $RequestId -BasePath $BasePath
        $verified=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
        $verifiedRejected=@($verified.Events|Where-Object{
            $_.EventType -eq 'RequestRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $RequestId
        })
        $verifiedHistory=Get-Qwen36ConversationRequestStatusHistory -Conversation $verified -RequestId $RequestId
        if([string]$verified.Metadata.Status -cne 'Active' -or [string]$verified.Metadata.LastRequestId -cne $RequestId -or
           $verifiedRejected.Count -ne 1 -or $verifiedHistory.ActiveEvents.Count -ne 1){
            throw 'The caller pre-dispatch rejection and matching Active status did not survive exact read-back.'
        }
        return [pscustomobject]@{
            Status='Active';Recovered=$true;Outcome='RejectedBeforeDispatch'
            RecoveryPhase='PreDispatchRecovered';RecoveryVerified=$true;RequestId=$RequestId
        }
    }finally{
        if($owns){try{$mutex.ReleaseMutex()}catch{}}
        $mutex.Dispose()
    }
}

function Recover-Qwen36ConversationPendingRequest {
    param([Parameter(Mandatory=$true)][string]$ConversationId,[string]$BasePath='')
    $conversation=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
    if([string]$conversation.Metadata.Status -ne 'RequestPending'){
        return [pscustomobject]@{Status=[string]$conversation.Metadata.Status;Recovered=$false;RecoveryPhase='NoPendingRequest'}
    }
    $prepared=@($conversation.Events|Where-Object {$_.EventType -eq 'RequestPrepared'})
    if($prepared.Count -eq 0){
        Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'Corrupt' -Reason 'RequestPending metadata has no RequestPrepared event.' -BasePath $BasePath
        throw 'Pending conversation has no prepared request record.'
    }
    $pending=$prepared[$prepared.Count-1]
    $requestId=[string]$pending.Data.RequestId
    if($requestId -notmatch '^[0-9a-fA-F]{32}$'){throw 'Pending conversation RequestPrepared has a malformed RequestId.'}
    $refreshed=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
    $terminal=@($refreshed.Events|Where-Object {
        $rid=if($null -ne $_.Data.PSObject.Properties['RequestId']){[string]$_.Data.RequestId}else{''}
        ($rid -ceq $requestId) -and ($_.EventType -in @('RequestResponseReceived','RequestTerminalFailure','RequestOutcomeUnknown','RequestRejectedBeforeDispatch','RequestPreflightFailed'))
    })
    if($terminal.Count -gt 0){
        $last=$terminal[$terminal.Count-1]
        if([string]$last.EventType -eq 'RequestOutcomeUnknown' -and [string]$refreshed.Metadata.Status -eq 'RequestPending'){
            # Let global recovery validate dispatch, lease and archive identity before
            # reporting Phase A. The local event alone is not a global recovery proof.
        }else{
            if([string]$last.EventType -eq 'RequestResponseReceived' -and [string]$refreshed.Metadata.Status -eq 'RequestPending'){
                $parityProperty=$last.Data.PSObject.Properties['PromptCountParityPassed']
                if($null -eq $parityProperty -or -not [bool]$last.Data.PromptCountParityPassed){
                    Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'ParityMismatch' -Reason 'Recovered response lacks verified completion prompt-token parity.' -RequestId $requestId -BasePath $BasePath
                    return [pscustomobject]@{Status='ParityMismatch';Recovered=$true;Outcome='CompletedWithParityMismatch';RecoveryPhase='TerminalRecovered'}
                }
                Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'Active' -Reason 'Recovered a durable terminal response from the append-only conversation journal.' -RequestId $requestId -BasePath $BasePath
                return [pscustomobject]@{Status='Active';Recovered=$true;Outcome='Completed';RecoveryPhase='TerminalRecovered'}
            }
            if([string]$last.EventType -eq 'RequestTerminalFailure' -and [string]$refreshed.Metadata.Status -eq 'RequestPending'){
                Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'Active' -Reason 'Recovered a durable terminal HTTP/runtime failure; the request was not retried.' -RequestId $requestId -BasePath $BasePath
                return [pscustomobject]@{Status='Active';Recovered=$true;Outcome='TerminalFailure';RecoveryPhase='TerminalRecovered'}
            }
            if([string]$last.EventType -eq 'RequestRejectedBeforeDispatch' -and [string]$refreshed.Metadata.Status -eq 'RequestPending'){
                Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'Active' -Reason 'Recovered a request proven not dispatched; it was not replayed.' -RequestId $requestId -BasePath $BasePath
                return [pscustomobject]@{Status='Active';Recovered=$true;Outcome='RejectedBeforeDispatch';RecoveryPhase='PreDispatchRecovered'}
            }
            return [pscustomobject]@{Status=[string]$refreshed.Metadata.Status;Recovered=$false;RecoveryPhase='ContradictoryLocalState'}
        }
    }

    $leaseRecovery=Recover-Qwen36AbandonedInteractiveLease -BasePath $BasePath
    $leaseStatus=[string](Get-Qwen36InteractiveProperty -Object $leaseRecovery -Name 'Status' -Default '')
    $leasePhase=[string](Get-Qwen36InteractiveProperty -Object $leaseRecovery -Name 'RecoveryPhase' -Default '')
    if($leaseStatus -ceq 'Busy' -or $leasePhase -in @('Busy','BusyAfterRecovery')){
        return [pscustomobject]@{
            Status='RequestPending';Recovered=$false;RecoveryPhase='Busy'
            RecoveryVerified=$false;IdentityAvailable=$false
            Reason='Another participating interactive client currently owns the generation mutex. No prior lease identity was read or inferred.'
        }
    }
    if($leaseStatus -ceq 'Free' -or $leasePhase -ceq 'Free'){
        return (Complete-Qwen36ConversationPendingRequestWithoutLease -ConversationId $ConversationId -RequestId $requestId -UserText ([string]$pending.Data.UserText) -BasePath $BasePath)
    }
    $phase=[string]$leaseRecovery.RecoveryPhase
    $previousRequestId=[string]$leaseRecovery.PreviousRequestId
    if([string]::IsNullOrWhiteSpace($previousRequestId)){$previousRequestId=[string]$leaseRecovery.RequestId}
    $previousConversationId=[string]$leaseRecovery.PreviousConversationId
    if([string]::IsNullOrWhiteSpace($previousConversationId)){$previousConversationId=[string]$leaseRecovery.ConversationId}
    $blockedStatus=if([string]$leaseRecovery.Status -eq 'Busy'){'RequestPending'}else{'BlockedUnresolved'}

    if($phase -ceq 'UnknownReconciledAwaitingNoRetry'){
        if($previousConversationId -ceq $ConversationId -and $previousRequestId -ceq $requestId){
            $unknownReadback=Get-Qwen36VerifiedPendingUnknownOutcomeReadback -ConversationId $ConversationId -RequestId $requestId -BasePath $BasePath
            return [pscustomobject]@{
                Status='OutcomeUnknown';Recovered=$true;Outcome='OutcomeUnknown'
                RecoveryPhase=$phase;RecoveryVerified=$true;GlobalLaneBlocked=$true
                RequestId=$requestId;PreviousRequestId=$previousRequestId;PreviousConversationId=$previousConversationId
                PreviousLeaseId=[string]$leaseRecovery.PreviousLeaseId;PreviousDispatchId=[string]$leaseRecovery.PreviousDispatchId
                Reason=[string]$unknownReadback.Metadata.StatusReason
            }
        }
        return [pscustomobject]@{
            Status=$blockedStatus;Recovered=$false;RecoveryPhase=$phase;RecoveryVerified=$true
            RequestId=$requestId;PreviousRequestId=$previousRequestId;PreviousConversationId=$previousConversationId
            PreviousLeaseId=[string]$leaseRecovery.PreviousLeaseId;PreviousDispatchId=[string]$leaseRecovery.PreviousDispatchId
            Lease=$leaseRecovery.PreviousLease;Reason=('A different prior conversation has an unknown outcome and still owns the global lane. The caller conversation was not modified. '+[string]$leaseRecovery.Reason)
        }
    }

    if($phase -ceq 'GlobalNoRetryPersistedAwaitingFinalization'){
        return [pscustomobject]@{
            Status='BlockedUnresolved';Recovered=$false;RecoveryPhase=$phase;RecoveryVerified=$false
            RequestId=$requestId;PreviousRequestId=$previousRequestId;PreviousConversationId=$previousConversationId
            PreviousLeaseId=[string]$leaseRecovery.PreviousLeaseId;PreviousDispatchId=[string]$leaseRecovery.PreviousDispatchId
            Lease=$leaseRecovery.PreviousLease;Reason=[string]$leaseRecovery.Reason
        }
    }

    if($phase -ceq 'AcknowledgementFinalized'){
        $activeAfter=Get-Qwen36LeaseActive -BasePath $BasePath
        if([string]$activeAfter.Status -ne 'Free' -or
           [string]$activeAfter.RequestId -cne $previousRequestId -or
           [string]$activeAfter.ConversationId -cne $previousConversationId){
            return [pscustomobject]@{
                Status='BlockedUnresolved';Recovered=$false;RecoveryPhase='NewerLeaseOwnsLane';RecoveryVerified=$false
                RequestId=$requestId;PreviousRequestId=$previousRequestId;PreviousConversationId=$previousConversationId
                PreviousLeaseId=[string]$leaseRecovery.PreviousLeaseId;PreviousDispatchId=[string]$leaseRecovery.PreviousDispatchId
                Lease=$leaseRecovery.PreviousLease;Reason='The prior acknowledgement is finalized, but a newer lease owns the lane. The caller request was not mutated.'
            }
        }
        if($previousConversationId -ceq $ConversationId -and $previousRequestId -ceq $requestId){
            $conversation=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
            $identity=Get-Qwen36UnknownOutcomeIdentityEvidence -RequestId $previousRequestId -ConversationId $ConversationId -BasePath $BasePath -RequireGlobalAcknowledgement
            $history=Get-Qwen36ConversationRequestStatusHistory -Conversation $conversation -RequestId $previousRequestId
            if([string]$conversation.Metadata.Status -cne 'Active' -or
               [string]$conversation.Metadata.LastRequestId -cne $previousRequestId -or
               $null -eq $identity.GlobalAcknowledgement -or $null -eq $identity.ConversationAcknowledgement -or
               $history.ActiveEvents.Count -ne 1){
                throw 'Same-conversation Phase B read-back did not verify the exact acknowledged Active state.'
            }
            return [pscustomobject]@{
                Status='Active';Recovered=$true;Outcome='UnknownOutcomeAcknowledgedWithoutRetry'
                RecoveryPhase=$phase;RecoveryVerified=$true;RequestId=$requestId
                PreviousRequestId=$previousRequestId;PreviousConversationId=$previousConversationId
            }
        }
        return (Complete-Qwen36ConversationPendingRequestWithoutLease -ConversationId $ConversationId -RequestId $requestId -UserText ([string]$pending.Data.UserText) -BasePath $BasePath)
    }

    if($phase -in @('Busy','OwnerStillActive','RecoveryFailedClosed','NewerLeaseOwnsLane')){
        return [pscustomobject]@{
            Status=$blockedStatus;Recovered=$false;RecoveryPhase=$phase;RecoveryVerified=[bool]$leaseRecovery.RecoveryVerified
            RequestId=$requestId;PreviousRequestId=$previousRequestId;PreviousConversationId=$previousConversationId
            PreviousLeaseId=[string]$leaseRecovery.PreviousLeaseId;PreviousDispatchId=[string]$leaseRecovery.PreviousDispatchId
            Lease=$leaseRecovery.PreviousLease;Reason=('Global interactive lease recovery is blocked. '+[string]$leaseRecovery.Reason)
        }
    }

    $conversation=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
    if([string]$conversation.Metadata.Status -eq 'OutcomeUnknown'){
        $unknownReadback=Get-Qwen36VerifiedPendingUnknownOutcomeReadback -ConversationId $ConversationId -RequestId $requestId -BasePath $BasePath
        return [pscustomobject]@{Status='OutcomeUnknown';Recovered=$true;Outcome='OutcomeUnknown';RecoveryPhase='UnknownReconciledAwaitingNoRetry';RecoveryVerified=$true;RequestId=$requestId}
    }
    if([string]$conversation.Metadata.Status -eq 'Active'){
        $alreadyRejected=@($conversation.Events|Where-Object{$_.EventType -eq 'RequestRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $requestId})
        if($alreadyRejected.Count -eq 1){return [pscustomobject]@{Status='Active';Recovered=$true;Outcome='RejectedBeforeDispatch';RecoveryPhase='PreDispatchRecovered';RequestId=$requestId}}
        $statusHistory=Get-Qwen36ConversationRequestStatusHistory -Conversation $conversation -RequestId $requestId
        if($statusHistory.ActiveEvents.Count -eq 1){return [pscustomobject]@{Status='Active';Recovered=$true;Outcome='TerminalRecovered';RecoveryPhase='TerminalRecovered';RequestId=$requestId}}
    }
    if([string]$leaseRecovery.Status -eq 'Free'){
        return (Complete-Qwen36ConversationPendingRequestWithoutLease -ConversationId $ConversationId -RequestId $requestId -UserText ([string]$pending.Data.UserText) -BasePath $BasePath)
    }
    return [pscustomobject]@{Status='RequestPending';Recovered=$false;RecoveryPhase=$phase;RecoveryVerified=$false;Reason='Prepared request is awaiting exact lease recovery; no new generation is permitted.'}
}

function Get-Qwen36RuntimeIdentityForTurn {
    param(
        [Parameter(Mandatory=$true)][string]$StatePath,
        [Parameter(Mandatory=$true)][string]$ExpectedApiBaseUri,
        [Parameter(Mandatory=$true)][string]$ExpectedApiModelId,
        [scriptblock]$RuntimeValidator=$null
    )
    if($null -ne $RuntimeValidator){$runtime=& $RuntimeValidator -StatePath $StatePath}
    else{$runtime=Assert-Qwen36InteractiveRuntime -StatePath $StatePath}
    if($null -eq $runtime){throw 'Runtime identity validator returned no runtime record.'}
    if([string]$runtime.ApiBaseUri -cne $ExpectedApiBaseUri){throw 'The verified RustingStrata API endpoint differs from the console endpoint. Generation is blocked.'}
    if([string]$runtime.ApiModelId -cne $ExpectedApiModelId){throw 'The verified Qwen API model differs from the console model. Generation is blocked.'}
    $profile=Get-Qwen36ContextProfile -ContextTokens ([int]$runtime.ContextTokens)
    if($null -eq $runtime.PSObject.Properties['ContextProfileId']){$runtime|Add-Member -NotePropertyName ContextProfileId -NotePropertyValue ([string]$profile.Id)}
    elseif([string]$runtime.ContextProfileId -cne [string]$profile.Id){throw 'Runtime context profile ID does not match the verified context token count.'}
    if([int]$runtime.Slots -ne 1){throw 'The verified runtime no longer satisfies the one-slot interactive contract.'}
    return $runtime
}

function Recover-Qwen36ConversationUnknownAcknowledgement {
    param([Parameter(Mandatory=$true)][string]$ConversationId,[string]$BasePath='',[string]$ExpectedRequestId='',[switch]$CallerOwnsMutex)
    $paths=Get-Qwen36LeasePaths -BasePath $BasePath
    $preConversation=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
    $preRequestId=[string]$ExpectedRequestId
    if([string]::IsNullOrWhiteSpace($preRequestId)){
        $prePrepared=@($preConversation.Events|Where-Object {$_.EventType -eq 'RequestOutcomeUnknownAcknowledgementPrepared'})
        if($prePrepared.Count -gt 0){
            $preRequestId=[string]$prePrepared[$prePrepared.Count-1].Data.RequestId
            if($preRequestId -notmatch '^[0-9a-fA-F]{32}$'){throw 'Prepared no-retry acknowledgement has a missing or malformed RequestId; recovery remains blocked.'}
        }else{
            $preLeaseEvents=@(Read-Qwen36EventLog -Path $paths.EventsPath)
            $preUnknownEvents=@($preConversation.Events|Where-Object{$_.EventType -eq 'RequestOutcomeUnknown'})
            for($preIndex=$preUnknownEvents.Count-1;$preIndex -ge 0;$preIndex--){
                $candidate=[string]$preUnknownEvents[$preIndex].Data.RequestId
                $candidateAck=@($preLeaseEvents|Where-Object{
                    [string]$_.Data.RequestId -ceq $candidate -and $_.EventType -eq 'UnknownOutcomeAcknowledgedWithoutRetry' -and
                    [string]$_.Data.ConversationId -ceq $ConversationId
                })
                if($candidateAck.Count -eq 1){$preRequestId=$candidate;break}
            }
        }
    }
    # Historical and current identity are resolved only after this routine owns
    # the shared mutex, or after the caller explicitly proves it owns that mutex.
    $isHistoricalRequest=$false
    $mutex=$null
    $owns=$false
    $borrowed=[bool]$CallerOwnsMutex
    try{
        if(-not $borrowed){
            $mutex=[System.Threading.Mutex]::new($false,$paths.MutexName)
            try{$owns=$mutex.WaitOne(0)}catch [System.Threading.AbandonedMutexException]{$owns=$true}
            if(-not $owns){throw 'Cannot recover a no-retry acknowledgement while another participating interactive client holds the generation lane.'}
        }
        $conversation=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
        $prepared=@($conversation.Events|Where-Object {$_.EventType -eq 'RequestOutcomeUnknownAcknowledgementPrepared'})
            $requestId=''
            if(-not [string]::IsNullOrWhiteSpace($ExpectedRequestId)){
                if($ExpectedRequestId -notmatch '^[0-9a-fA-F]{32}$'){throw 'Selected historical acknowledgement RequestId is malformed.'}
                $matchingPrepared=@($prepared|Where-Object{[string]$_.Data.RequestId -ceq $ExpectedRequestId})
                if($matchingPrepared.Count -gt 1){throw 'Duplicate prepared acknowledgement intents exist for the selected RequestId.'}
                $requestId=$ExpectedRequestId
            }elseif($prepared.Count -gt 0){
                $intent=$prepared[$prepared.Count-1]
                $requestId=[string]$intent.Data.RequestId
            }else{
                # A crash can occur after the global no-retry acknowledgement is durable
                # but before the conversation intent/acknowledgement is finalized.
                $leasePaths=Get-Qwen36LeasePaths -BasePath $BasePath
                $leaseEvents=@(Read-Qwen36EventLog -Path $leasePaths.EventsPath)
                $unknownEvents=@($conversation.Events|Where-Object{$_.EventType -eq 'RequestOutcomeUnknown'})
                for($index=$unknownEvents.Count-1;$index -ge 0;$index--){
                    $candidate=[string]$unknownEvents[$index].Data.RequestId
                    if($candidate -notmatch '^[0-9a-fA-F]{32}$'){continue}
                    $globalAck=@($leaseEvents|Where-Object{
                        $rid=if($null -ne $_.Data.PSObject.Properties['RequestId']){[string]$_.Data.RequestId}else{''}
                        $rid -ceq $candidate -and $_.EventType -eq 'UnknownOutcomeAcknowledgedWithoutRetry' -and [string]$_.Data.ConversationId -ceq $ConversationId
                    })
                    if($globalAck.Count -gt 1){throw 'Duplicate global no-retry acknowledgement records exist for this conversation request.'}
                    if($globalAck.Count -eq 1){$requestId=$candidate;break}
                }
                if([string]::IsNullOrWhiteSpace($requestId)){return [pscustomobject]@{Status='NoPendingAcknowledgement';Recovered=$false}}
            }
            if($requestId -notmatch '^[0-9a-fA-F]{32}$'){throw 'Pending no-retry acknowledgement RequestId is malformed.'}
            # Validate active or archived request identity before any acknowledgement write.
            $identity=Get-Qwen36UnknownOutcomeIdentityEvidence -RequestId $requestId -ConversationId $ConversationId -BasePath $BasePath
            $isHistoricalRequest=[bool]$identity.IsHistorical
            if($isHistoricalRequest -and $null -eq $identity.GlobalAcknowledgement){
                throw 'Historical acknowledgement recovery requires an exact already-durable global no-retry acknowledgement.'
            }
            if($null -ne $identity.ConversationAcknowledgement -and $null -eq $identity.GlobalAcknowledgement){
                throw 'Conversation no-retry acknowledgement exists without its exact global acknowledgement; recovery remains blocked.'
            }
            # Validate the exact request journal before interpreting any acknowledgement.
            # A missing conversation acknowledgement remains recoverable only while the
            # durable history is the valid Pending -> OutcomeUnknown crash intermediate.
            $requestStatusHistory=Get-Qwen36ConversationRequestStatusHistory -Conversation $conversation -RequestId $requestId
            $unknownStatusEvents=@($requestStatusHistory.Events|Where-Object{[string]$_.Data.Status -ceq 'OutcomeUnknown'})
            if($requestStatusHistory.RequestPendingEvents.Count -ne 1 -or $unknownStatusEvents.Count -ne 1){
                throw 'No-retry acknowledgement recovery requires exactly one matching Pending -> OutcomeUnknown status history; no conversation state was advanced.'
            }
            $finalized=@($conversation.Events|Where-Object {
                $eventRequestId=if($null -ne $_.Data.PSObject.Properties['RequestId']){[string]$_.Data.RequestId}else{''}
                ($eventRequestId -ceq $requestId) -and $_.EventType -eq 'RequestOutcomeUnknownAcknowledged'
            })
            if($finalized.Count -gt 1){throw 'Duplicate no-retry acknowledgement records exist for the same RequestId.'}
            if($finalized.Count -eq 0){
                $active=Get-Qwen36LeaseActive -BasePath $BasePath
                if([bool]$identity.IsHistorical){
                    # A historical request may proceed only with the exact existing global
                    # acknowledgement proven against its own archive. Never write to the
                    # newer lease or synthesize an acknowledgement for an old request.
                    if($null -eq $identity.GlobalAcknowledgement){
                        throw 'Historical conversation acknowledgement has no exact durable global no-retry event.'
                    }
                }elseif([string]$active.Status -eq 'OutcomeUnknown' -and
                    [string]$active.RequestId -ceq $requestId -and [string]$active.ConversationId -ceq $ConversationId){
                    if($null -eq $identity.GlobalAcknowledgement){
                        throw 'A prepared no-retry intent is not operator authorization. The exact global no-retry acknowledgement must be durably recorded through explicit confirmation before conversation recovery can continue.'
                    }
                    # The stored Status intentionally remains OutcomeUnknown. The explicit
                    # resolver records acknowledgement-pending in the separate Outcome
                    # field; the validated exact global record authorizes this recovery step.
                }elseif([string]$active.Status -ceq 'OutcomeUnknownAcknowledgementPending' -and
                    [string]$active.RequestId -ceq $requestId -and [string]$active.ConversationId -ceq $ConversationId -and
                    $null -ne $identity.GlobalAcknowledgement){
                    # The validated global acknowledgement already exists. Continue only
                    # the conversation/campaign half of the same request-scoped recovery.
                }else{
                    throw ('The exact request is not the current recoverable unknown lease: '+[string]$active.Status)
                }
                $conversation=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
                [void](Get-Qwen36ConversationRequestStatusHistory -Conversation $conversation -RequestId $requestId)
                $finalized=@($conversation.Events|Where-Object {
                    $eventRequestId=if($null -ne $_.Data.PSObject.Properties['RequestId']){[string]$_.Data.RequestId}else{''}
                    ($eventRequestId -ceq $requestId) -and $_.EventType -eq 'RequestOutcomeUnknownAcknowledged'
                })
                if($finalized.Count -eq 0){
                    [void](Add-Qwen36ConversationEvent -ConversationId $ConversationId -EventType 'RequestOutcomeUnknownAcknowledged' -Data ([ordered]@{
                        RequestId=$requestId;ConversationId=$ConversationId;LeaseId=$identity.LeaseId;DispatchId=$identity.DispatchId
                        AcknowledgedAtUtc=[DateTime]::UtcNow.ToString('o');NoRetry=$true;RecoveredFromPreparedAcknowledgement=$true
                    }) -BasePath $BasePath)
                }elseif($finalized.Count -ne 1){throw 'No-retry acknowledgement was concurrently duplicated; refusing to continue.'}
            }

            $identity=Get-Qwen36UnknownOutcomeIdentityEvidence -RequestId $requestId -ConversationId $ConversationId -BasePath $BasePath -RequireGlobalAcknowledgement
            $leasePaths=Get-Qwen36LeasePaths -BasePath $BasePath
            $leaseEvents=@(Read-Qwen36EventLog -Path $leasePaths.EventsPath)
            $globalAcknowledgement=@($leaseEvents|Where-Object {
                $eventRequestId=if($null -ne $_.Data.PSObject.Properties['RequestId']){[string]$_.Data.RequestId}else{''}
                ($eventRequestId -ceq $requestId) -and $_.EventType -eq 'UnknownOutcomeAcknowledgedWithoutRetry' -and
                [string]$_.Data.ConversationId -ceq $ConversationId
            })
            if($globalAcknowledgement.Count -ne 1){throw 'Matching global no-retry acknowledgement is not durable exactly once.'}
            $globalNoRetryProperty=$null
            if($null -ne $globalAcknowledgement[0].Data){$globalNoRetryProperty=$globalAcknowledgement[0].Data.PSObject.Properties['NoRetry']}
            if($null -eq $globalNoRetryProperty -or $globalNoRetryProperty.Value -isnot [bool] -or -not [bool]$globalNoRetryProperty.Value){
                throw 'Matching global no-retry acknowledgement must contain an actual Boolean true NoRetry value.'
            }
            $conversation=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
            [void](Get-Qwen36ConversationRequestStatusHistory -Conversation $conversation -RequestId $requestId)
            $durableAcknowledgement=@($conversation.Events|Where-Object {
                $eventRequestId=if($null -ne $_.Data.PSObject.Properties['RequestId']){[string]$_.Data.RequestId}else{''}
                ($eventRequestId -ceq $requestId) -and $_.EventType -eq 'RequestOutcomeUnknownAcknowledged'
            })
            if($durableAcknowledgement.Count -ne 1){throw 'Matching conversation no-retry acknowledgement is not durable exactly once.'}
            # Acknowledgement recovery may encounter an old conversation after its
            # LastRequestId has advanced. Never overwrite newer metadata or release a
            # lease which now belongs to another request.
            if([string]$conversation.Metadata.LastRequestId -cne $requestId){
                $active=Get-Qwen36LeaseActive -BasePath $BasePath
                if([string]$active.RequestId -ceq $requestId -and [string]$active.Status -cne 'Free'){
                    throw 'Conversation advanced beyond the acknowledged RequestId while its original global lease is still active; the lane remains blocked.'
                }
                $activePath=$leasePaths.ActivePath
                $activeBefore=if(Test-Path -LiteralPath $activePath -PathType Leaf){[IO.File]::ReadAllText($activePath)}else{''}
                if(Get-Command Complete-Qwen36RpgCampaignUnknownAcknowledgement -ErrorAction SilentlyContinue){
                    [void](Complete-Qwen36RpgCampaignUnknownAcknowledgement -ConversationId $ConversationId -RequestId $requestId -BasePath $BasePath)
                }
                $activeAfter=if(Test-Path -LiteralPath $activePath -PathType Leaf){[IO.File]::ReadAllText($activePath)}else{''}
                if($activeBefore -cne $activeAfter){throw 'Superseded historical recovery unexpectedly changed active.json; the newer request must remain untouched.'}
                return [pscustomobject]@{Status='AcknowledgedSuperseded';Recovered=($finalized.Count -eq 0);RequestId=$requestId}
            }
            $activeReason='The prior request remains unknown and was explicitly acknowledged without retry.'
            if([string]$conversation.Metadata.Status -in @('RequestPending','OutcomeUnknown')){
                # The exact Pending -> OutcomeUnknown journal and durable global
                # acknowledgement were verified above. Repair stale metadata without
                # fabricating another OutcomeUnknown event, then append Active.
                Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'Active' -Reason $activeReason -RequestId $requestId -BasePath $BasePath
            }elseif([string]$conversation.Metadata.Status -eq 'Active'){
                # Recover metadata-first partial writes without duplicating a durable event.
                [void](Ensure-Qwen36ConversationActiveStatusEvent -ConversationId $ConversationId -RequestId $requestId -Reason $activeReason -BasePath $BasePath)
            }else{
                throw ('Acknowledged conversation has an unexpected current status: '+[string]$conversation.Metadata.Status)
            }
            # Metadata and its append-only Active status event are separate writes.
            # Re-read both before the generation lane can be released.
            $conversation=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
            $verifiedStatusHistory=Get-Qwen36ConversationRequestStatusHistory -Conversation $conversation -RequestId $requestId
            if($verifiedStatusHistory.ActiveEvents.Count -ne 1){
                throw 'The matching durable Active status event is missing or duplicated after no-retry acknowledgement; the global lane remains blocked.'
            }
            $active=Get-Qwen36LeaseActive -BasePath $BasePath
            if([string]$active.RequestId -cne $requestId -or [string]$active.ConversationId -cne $ConversationId){
                $activePath=$leasePaths.ActivePath
                $activeBefore=if(Test-Path -LiteralPath $activePath -PathType Leaf){[IO.File]::ReadAllText($activePath)}else{''}
                if(Get-Command Complete-Qwen36RpgCampaignUnknownAcknowledgement -ErrorAction SilentlyContinue){
                    [void](Complete-Qwen36RpgCampaignUnknownAcknowledgement -ConversationId $ConversationId -RequestId $requestId -BasePath $BasePath)
                }
                $activeAfter=if(Test-Path -LiteralPath $activePath -PathType Leaf){[IO.File]::ReadAllText($activePath)}else{''}
                if($activeBefore -cne $activeAfter){throw 'Historical campaign finalization unexpectedly changed the newer active.json lease.'}
                return [pscustomobject]@{Status='AcknowledgedSuperseded';Recovered=($finalized.Count -eq 0);RequestId=$requestId}
            }
            if($owns -or $borrowed){
                [void](Complete-Qwen36UnknownLeaseAcknowledgement -RequestId $requestId -ConversationId $ConversationId -BasePath $BasePath -CallerOwnsMutex)
            }else{
                [void](Complete-Qwen36UnknownLeaseAcknowledgement -RequestId $requestId -ConversationId $ConversationId -BasePath $BasePath)
            }
            return [pscustomobject]@{Status='Acknowledged';Recovered=($finalized.Count -eq 0);RequestId=$requestId}

    }finally{
        if($owns){try{$mutex.ReleaseMutex()}catch{}}
        if($null -ne $mutex){$mutex.Dispose()}
    }
}


function Get-Qwen36InteractiveBudgetTelemetry {
    param(
        [Parameter(Mandatory=$true)][int]$InputTokens,
        [Parameter(Mandatory=$true)]$Budget,
        [Parameter(Mandatory=$true)][int]$ContextTokens,
        [Parameter(Mandatory=$true)][string]$ContextProfileId
    )
    return [ordered]@{
        InputTokens=$InputTokens
        RequestedOutputTokens=[int]$Budget.RequestedOutputTokens
        EffectiveOutputTokens=[int]$Budget.EffectiveOutputTokens
        ThinkingBudgetTokens=[int]$Budget.ThinkingBudgetTokens
        MinimumVisibleTokens=[int]$Budget.MinimumVisibleTokens
        VisibleResponseAllowanceTokens=[int]$Budget.VisibleResponseAllowanceTokens
        AvailableOutputTokens=[int]$Budget.AvailableOutputTokens
        TemplateReserveTokens=[int]$Budget.TemplateReserveTokens
        SafetyMarginTokens=[int]$Budget.SafetyMarginTokens
        ContextTokens=$ContextTokens
        ContextProfileId=$ContextProfileId
        RequiredTokens=[int]$Budget.RequiredTokens
        Fits=[bool]$Budget.Fits
    }
}

function Assert-Qwen36ConversationRequestMayDispatch {
    param(
        [Parameter(Mandatory=$true)][string]$ConversationId,
        [Parameter(Mandatory=$true)][string]$RequestId,
        [Parameter(Mandatory=$true)][string]$PayloadSha256,
        [Parameter(Mandatory=$true)]$Lease,
        [string]$BasePath=''
    )
    $conversation=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
    if([string]$conversation.Metadata.Status -cne 'RequestPending' -or [string]$conversation.Metadata.LastRequestId -cne $RequestId){
        throw 'Conversation admission state no longer identifies this exact RequestPending request; dispatch was refused.'
    }
    $prepared=@($conversation.Events|Where-Object{$_.EventType -eq 'RequestPrepared' -and [string]$_.Data.RequestId -ceq $RequestId})
    if($prepared.Count -ne 1 -or [string]$prepared[0].Data.RequestSha256 -cne $PayloadSha256){
        throw 'Dispatch requires exactly one matching RequestPrepared event with the exact payload SHA-256.'
    }
    $pending=@($conversation.Events|Where-Object{
        $_.EventType -eq 'ConversationStatusChanged' -and [string]$_.Data.Status -ceq 'RequestPending' -and [string]$_.Data.RequestId -ceq $RequestId
    })
    if($pending.Count -ne 1 -or [int]$prepared[0].Sequence -ge [int]$pending[0].Sequence){
        throw 'Dispatch requires one ordered RequestPending status event after RequestPrepared.'
    }
    $terminalEventTypes=@('RequestResponseReceived','RequestTerminalFailure','RequestOutcomeUnknown','RequestRejectedBeforeDispatch','RequestPreflightFailed','RequestOutcomeUnknownAcknowledged')
    $terminal=@($conversation.Events|Where-Object{
        if([string]$_.EventType -notin $terminalEventTypes){$false}
        elseif($null -eq $_.Data){$false}
        else{
            $requestIdProperty=$_.Data.PSObject.Properties['RequestId']
            $null -ne $requestIdProperty -and [string]$requestIdProperty.Value -ceq $RequestId
        }
    })
    if($terminal.Count -gt 0){
        throw ('A durable terminal or pre-dispatch rejection record already exists for this RequestId; dispatch is prohibited. EventType='+[string]$terminal[0].EventType)
    }
    $active=Get-Qwen36LeaseActive -BasePath $BasePath
    if([string]$active.Status -cne 'Acquired' -or
       [string]$active.RequestId -cne $RequestId -or
       [string]$active.ConversationId -cne $ConversationId -or
       [string]$active.LeaseId -cne [string]$Lease.LeaseId -or
       [string]$active.PayloadSha256 -cne $PayloadSha256 -or
       [int]$active.OwnerPid -ne [int]$Lease.OwnerPid -or
       [int]$active.OwnerThreadId -ne [int]$Lease.OwnerThreadId){
        throw 'The global acquired lease no longer matches the exact conversation/request/owner identity; dispatch was refused.'
    }
    $leasePaths=Get-Qwen36LeasePaths -BasePath $BasePath
    $leaseEvents=@(Read-Qwen36EventLog -Path $leasePaths.EventsPath)
    $acquired=@($leaseEvents|Where-Object{$_.EventType -eq 'InteractiveLeaseAcquired' -and [string]$_.Data.RequestId -ceq $RequestId})
    if($acquired.Count -ne 1 -or
       [string]$acquired[0].Data.LeaseId -cne [string]$Lease.LeaseId -or
       [string]$acquired[0].Data.ConversationId -cne $ConversationId -or
       [string]$acquired[0].Data.PayloadSha256 -cne $PayloadSha256 -or
       [int]$acquired[0].Data.OwnerPid -ne [int]$Lease.OwnerPid){
        throw 'The durable InteractiveLeaseAcquired record does not match this request; dispatch was refused.'
    }
    $acquiredThread=$acquired[0].Data.PSObject.Properties['OwnerThreadId']
    if($null -ne $acquiredThread -and [int]$acquiredThread.Value -ne [int]$Lease.OwnerThreadId){
        throw 'The durable InteractiveLeaseAcquired owner thread does not match this request; dispatch was refused.'
    }
    $acquiredStart=$acquired[0].Data.PSObject.Properties['OwnerProcessStartTimeUtc']
    if($null -ne $acquiredStart -and
       [string]$acquiredStart.Value -cne [string]$Lease.OwnerProcessStartTimeUtc){
        throw 'The durable InteractiveLeaseAcquired process-start identity does not match this request; dispatch was refused.'
    }
    $dispatchEvents=@($leaseEvents|Where-Object{$_.EventType -eq 'InteractiveDispatchStarted' -and [string]$_.Data.RequestId -ceq $RequestId})
    if($dispatchEvents.Count -ne 0){throw 'This RequestId already has a dispatch-start record; duplicate dispatch is prohibited.'}
    return [pscustomobject]@{Passed=$true;ConversationId=$ConversationId;RequestId=$RequestId;LeaseId=[string]$Lease.LeaseId;PreparedEventId=[string]$prepared[0].EventId;PendingEventId=[string]$pending[0].EventId}
}

function Get-Qwen36ConversationRequestAdmissionDuplicates {
    param([object[]]$Events,[Parameter(Mandatory=$true)][string]$RequestId)
    $matches=New-Object System.Collections.ArrayList
    foreach($event in @($Events)){
        if($null -eq $event -or [string]$event.EventType -notin @('RequestPrepared','RequestRejectedBeforeDispatch')){continue}
        if($null -eq $event.Data){continue}
        $requestIdProperty=$event.Data.PSObject.Properties['RequestId']
        if($null -eq $requestIdProperty){continue}
        if([string]$requestIdProperty.Value -ceq $RequestId){[void]$matches.Add($event)}
    }
    return @($matches.ToArray())
}

function Enter-Qwen36ConversationRequestLease {
    param(
        [Parameter(Mandatory=$true)][string]$ConversationId,
        [Parameter(Mandatory=$true)][string]$RequestId,
        [Parameter(Mandatory=$true)][string]$PayloadSha256,
        [Parameter(Mandatory=$true)]$PreparedData,
        [string]$BasePath='',
        [scriptblock]$AfterRequestPendingCallback=$null
    )
    # The generation-lane mutex is the atomic admission/ownership boundary.
    # RequestPending is never published until this process already owns that lane.
    $admission=Enter-Qwen36InteractiveLease -ConversationId $ConversationId -RequestId $RequestId -PayloadSha256 $PayloadSha256 -BasePath $BasePath
    if([string]$admission.Status -ne 'Admitted'){return $admission}
    $lease=$admission.Lease
    $preparedWritten=$false
    try{
        $conversation=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
        if([string]$conversation.Metadata.Status -cne 'Active'){
            throw ('Conversation state changed before atomic request admission: '+[string]$conversation.Metadata.Status+'.')
        }
        $duplicate=@(Get-Qwen36ConversationRequestAdmissionDuplicates -Events $conversation.Events -RequestId $RequestId)
        if($duplicate.Count -gt 0){throw 'RequestId already exists in this conversation; duplicate admission is prohibited.'}
        [void](Add-Qwen36ConversationEvent -ConversationId $ConversationId -EventType 'RequestPrepared' -Data $PreparedData -BasePath $BasePath)
        $preparedWritten=$true
        Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'RequestPending' -Reason 'Request prepared under the owned experimental interactive generation lease.' -RequestId $RequestId -BasePath $BasePath
        if($null -ne $AfterRequestPendingCallback){& $AfterRequestPendingCallback ([pscustomobject]@{ConversationId=$ConversationId;RequestId=$RequestId;LeaseId=[string]$lease.LeaseId;Stage='RequestPendingLeaseOwned'})}
        [void](Assert-Qwen36ConversationRequestMayDispatch -ConversationId $ConversationId -RequestId $RequestId -PayloadSha256 $PayloadSha256 -Lease $lease -BasePath $BasePath)
        return [pscustomobject]@{Status='Admitted';Lease=$lease;Reason='The global generation lease was acquired before the request became RequestPending.'}
    }catch{
        $failure=$_.Exception.Message
        # While still holding the global generation mutex, make the pre-dispatch
        # rejection and conversation state durable before releasing admission.
        # This prevents a later client from observing a released lane with an
        # unresolved RequestPending marker for this RequestId.
        $rejectionPersisted=(-not $preparedWritten)
        if($preparedWritten){
            try{
                $afterFailure=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
                $alreadyRejected=@($afterFailure.Events|Where-Object{$_.EventType -eq 'RequestRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $RequestId})
                if($alreadyRejected.Count -eq 0){
                    [void](Add-Qwen36ConversationEvent -ConversationId $ConversationId -EventType 'RequestRejectedBeforeDispatch' -Data ([ordered]@{
                        RequestId=$RequestId;UserText=[string](Get-Qwen36InteractiveProperty -Object $PreparedData -Name 'UserText' -Default '')
                        Reason=$failure;NoDispatchEntered=$true;AtomicAdmissionFailed=$true
                    }) -BasePath $BasePath)
                }elseif($alreadyRejected.Count -gt 1){
                    throw 'Duplicate durable RequestRejectedBeforeDispatch records exist for the failed atomic admission.'
                }
                Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'Active' -Reason 'Request admission failed before HTTP dispatch; it was not replayed.' -RequestId $RequestId -BasePath $BasePath
                $rejectionPersisted=$true
            }catch{}
        }
        if($rejectionPersisted){
            try{Complete-Qwen36InteractiveLease -Lease $lease -Outcome RejectedBeforeDispatch -Reason $failure}catch{}
        }else{
            # Persistence failed. Close the handle without marking the lease Free;
            # the durable Acquired owner identity keeps other clients blocked until
            # this process exits and an abandoned-lease recovery can reconcile it.
            try{
                $heldMutex=$lease.Mutex
                $lease.Mutex=$null
                Close-Qwen36LeaseMutex -Mutex $heldMutex -OwnsMutex $true
            }catch{}
        }
        throw
    }
}

function Send-Qwen36ConversationTurn {
    param(
        [Parameter(Mandatory=$true)][string]$ConversationId,
        [Parameter(Mandatory=$true)][string]$UserText,
        [Parameter(Mandatory=$true)][string]$StatePath,
        [Parameter(Mandatory=$true)][string]$ApiBaseUri,
        [Parameter(Mandatory=$true)][string]$ApiModelId,
        [string]$BasePath='',
        [scriptblock]$RuntimeValidator=$null,
        [scriptblock]$CountTokenProvider=$null,
        [scriptblock]$CompletionTransport=$null,
        [scriptblock]$CompletionRequestBuilder=$null,
        [string]$RegistryPath='',
        [string]$RequestIdOverride='',
        [switch]$UseContextOverride,
        [string]$SystemPromptOverride='',
        [object[]]$HistoryOverride=@(),
        [int]$MinimumVisibleTokens=$script:Qwen36InteractiveMinimumVisibleTokens,
        [scriptblock]$ProgressCallback=$null,
        [scriptblock]$AfterPreDispatchRejectionPersistedCallback=$null
    )
    if([string]::IsNullOrWhiteSpace($UserText)){throw 'Message cannot be empty.'}
    [void](Recover-Qwen36ConversationUnknownAcknowledgement -ConversationId $ConversationId -BasePath $BasePath)
    $verifiedRuntime=Get-Qwen36RuntimeIdentityForTurn -StatePath $StatePath -ExpectedApiBaseUri $ApiBaseUri -ExpectedApiModelId $ApiModelId -RuntimeValidator $RuntimeValidator
    $conversation=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
    $contextTokens=[int]$conversation.Metadata.ContextTokens
    $contextProfile=Get-Qwen36ContextProfile -ContextTokens $contextTokens
    if([int]$verifiedRuntime.ContextTokens -ne $contextTokens -or [string]$verifiedRuntime.ContextProfileId -cne [string]$contextProfile.Id){
        throw ('Saved conversation uses '+$contextTokens+' tokens ('+$contextProfile.Id+'), but the live server uses '+[int]$verifiedRuntime.ContextTokens+' tokens. Change the server startup profile or open a matching conversation. No request was dispatched.')
    }
    if([string]$conversation.Metadata.Status -eq 'RequestPending'){
        $recovery=Recover-Qwen36ConversationPendingRequest -ConversationId $ConversationId -BasePath $BasePath
        if([string]$recovery.Status -ne 'Active'){throw ('Conversation remains blocked: '+[string]$recovery.Status+' '+[string]$recovery.Reason)}
        $conversation=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
    }
    if([string]$conversation.Metadata.Status -ne 'Active'){throw ('Conversation status blocks generation: '+[string]$conversation.Metadata.Status+'. '+[string]$conversation.Metadata.StatusReason)}
    if($UseContextOverride){
        if([string]::IsNullOrWhiteSpace($SystemPromptOverride)){throw 'A context override requires a non-empty RPG system/context packet.'}
        $history=@($HistoryOverride)
        foreach($message in $history){
            $role=[string](Get-Qwen36InteractiveProperty -Object $message -Name 'role' -Default '')
            $content=[string](Get-Qwen36InteractiveProperty -Object $message -Name 'content' -Default '')
            if($role -notin @('user','assistant') -or [string]::IsNullOrWhiteSpace($content)){throw 'Context override contains an invalid recent-turn message.'}
        }
        $effectiveSystemPrompt=$SystemPromptOverride
    }else{
        $history=@(Get-Qwen36ConversationHistory -ConversationId $ConversationId -BasePath $BasePath)
        $effectiveSystemPrompt=[string]$conversation.Metadata.SystemPrompt
    }
    if($null -ne $ProgressCallback){& $ProgressCallback ([pscustomobject]@{Stage='Preparing request';ElapsedSeconds=0;GeneratedCharacters=0})}
    $countHistory=@($history) + @([ordered]@{role='user';content=$UserText})
    $requestedMaxTokens=[int]$script:Qwen36InteractiveMaxTokens
    $requestedThinkingBudget=[int]$script:Qwen36InteractiveThinkingBudgetTokens
    try{$semanticProfileSnapshot=Get-Qwen36InteractiveSemanticProfileSnapshot -RegistryPath $RegistryPath}
    catch{
        $profileFailure=$_.Exception.Message
        [void](Add-Qwen36ConversationEvent -ConversationId $ConversationId -EventType 'RequestPreflightFailed' -Data ([ordered]@{FailureCode='SemanticProfileInvalid';PresetId='QWEN36-THINK-BASE';Reason=$profileFailure;CountDispatchEntered=$false;GenerationDispatched=$false}) -BasePath $BasePath)
        throw ('Qwen semantic registry profile validation failed before token counting or generation dispatch: '+$profileFailure)
    }
    $countRequest=New-Qwen36MessagesCountRequest -ApiModelId $ApiModelId -SystemPrompt $effectiveSystemPrompt -History $countHistory -MaxTokens $requestedMaxTokens -ThinkingBudgetTokens $requestedThinkingBudget
    $completionRequestArguments=@{ApiModelId=$ApiModelId;SystemPrompt=$effectiveSystemPrompt;History=$history;UserText=$UserText;MaxTokens=$requestedMaxTokens;ThinkingBudgetTokens=$requestedThinkingBudget;SemanticProfileSnapshot=$semanticProfileSnapshot}
    if($null -ne $CompletionRequestBuilder){$completionRequest=& $CompletionRequestBuilder @completionRequestArguments}
    else{$completionRequest=New-Qwen36CompletionRequest @completionRequestArguments}
    $parity=Test-Qwen36InteractiveMessageParity -CountRequest $countRequest -CompletionRequest $completionRequest -SemanticProfileSnapshot $semanticProfileSnapshot
    if(-not $parity.Passed){
        [void](Add-Qwen36ConversationEvent -ConversationId $ConversationId -EventType 'RequestParityMismatch' -Data ([ordered]@{Errors=@($parity.Errors);CountRequestSha256=(Get-Qwen36Sha256Text -Text $countRequest.RequestJson);CompletionRequestSha256=(Get-Qwen36Sha256Text -Text $completionRequest.RequestJson)}) -BasePath $BasePath)
        Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'ParityMismatch' -Reason (@($parity.Errors)-join '; ') -BasePath $BasePath
        throw ('Qwen count/completion message parity failed; no generation dispatched: '+(@($parity.Errors)-join '; '))
    }
    if($null -ne $CountTokenProvider){$inputTokens=[int](& $CountTokenProvider -ApiBaseUri $ApiBaseUri -CountRequest $countRequest)}
    else{$inputTokens=Get-Qwen36InputTokenCount -ApiBaseUri $ApiBaseUri -CountRequest $countRequest}
    if($null -ne $ProgressCallback){& $ProgressCallback ([pscustomobject]@{Stage='Prompt counted';ElapsedSeconds=0;InputTokens=$inputTokens;GeneratedCharacters=0})}
    $budget=Get-Qwen36InteractiveContextBudget -InputTokens $inputTokens -ContextTokens $contextTokens -MaxTokens $requestedMaxTokens -MinimumVisibleTokens $MinimumVisibleTokens -RequestedThinkingBudgetTokens $requestedThinkingBudget
    if(-not $budget.Fits){
        [void](Add-Qwen36ConversationEvent -ConversationId $ConversationId -EventType 'RequestPreflightFailed' -Data ([ordered]@{InputTokens=$inputTokens;RequiredTokens=$budget.RequiredTokens;ContextTokens=$budget.ContextTokens;ContextProfileId=$contextProfile.Id;MinimumVisibleTokens=$MinimumVisibleTokens;AvailableOutputTokens=$budget.AvailableOutputTokens;Reason='The selected context cannot preserve the configured minimum visible response allowance after the 384-token template reserve and 192-token safety margin.'}) -BasePath $BasePath)
        throw ('Context preflight rejected the request: input='+$inputTokens+'; required at least='+$budget.RequiredTokens+'; context='+$contextTokens+'; minimum visible response='+$MinimumVisibleTokens+'. No generation was sent and no text was truncated.')
    }
    $countRequest=New-Qwen36MessagesCountRequest -ApiModelId $ApiModelId -SystemPrompt $effectiveSystemPrompt -History $countHistory -MaxTokens ([int]$budget.EffectiveOutputTokens) -ThinkingBudgetTokens ([int]$budget.ThinkingBudgetTokens)
    $completionRequestArguments=@{ApiModelId=$ApiModelId;SystemPrompt=$effectiveSystemPrompt;History=$history;UserText=$UserText;MaxTokens=[int]$budget.EffectiveOutputTokens;ThinkingBudgetTokens=[int]$budget.ThinkingBudgetTokens;SemanticProfileSnapshot=$semanticProfileSnapshot}
    if($null -ne $CompletionRequestBuilder){$completionRequest=& $CompletionRequestBuilder @completionRequestArguments}
    else{$completionRequest=New-Qwen36CompletionRequest @completionRequestArguments}
    $parity=Test-Qwen36InteractiveMessageParity -CountRequest $countRequest -CompletionRequest $completionRequest -SemanticProfileSnapshot $semanticProfileSnapshot
    if(-not $parity.Passed){
        [void](Add-Qwen36ConversationEvent -ConversationId $ConversationId -EventType 'RequestParityMismatch' -Data ([ordered]@{Errors=@($parity.Errors);CountRequestSha256=(Get-Qwen36Sha256Text -Text $countRequest.RequestJson);CompletionRequestSha256=(Get-Qwen36Sha256Text -Text $completionRequest.RequestJson);ProfilePresetId=[string]$semanticProfileSnapshot.PresetId}) -BasePath $BasePath)
        Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'ParityMismatch' -Reason (@($parity.Errors)-join '; ') -BasePath $BasePath
        throw ('Qwen effective-budget request parity failed before dispatch: '+(@($parity.Errors)-join '; '))
    }
    if($null -ne $CountTokenProvider){$verifiedInputTokens=[int](& $CountTokenProvider -ApiBaseUri $ApiBaseUri -CountRequest $countRequest)}
    else{$verifiedInputTokens=Get-Qwen36InputTokenCount -ApiBaseUri $ApiBaseUri -CountRequest $countRequest}
    if($verifiedInputTokens -ne $inputTokens){throw ('Qwen prompt token count changed between target-budget preflight and effective-budget parity check ('+$inputTokens+' -> '+$verifiedInputTokens+'). No generation was dispatched.')}
    $requestId=if([string]::IsNullOrWhiteSpace($RequestIdOverride)){[Guid]::NewGuid().ToString('N')}else{$RequestIdOverride}
    if($requestId -notmatch '^[0-9a-fA-F]{32}$'){throw 'Requested RequestId override is malformed.'}
    $existingConversation=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
    $existingRequestIds=@(Get-Qwen36ConversationRequestAdmissionDuplicates -Events $existingConversation.Events -RequestId $requestId)
    if($existingRequestIds.Count -gt 0){throw 'RequestId override already exists in this conversation; duplicate preparation is prohibited.'}
    $requestHash=Get-Qwen36Sha256Text -Text $completionRequest.RequestJson
    $preparedData=[ordered]@{
        RequestId=$requestId;UserText=$UserText;RequestSha256=$requestHash;InputTokens=$inputTokens
        RequestedOutputTokens=$requestedMaxTokens;EffectiveOutputTokens=$budget.EffectiveOutputTokens
        ThinkingBudgetTokens=$budget.ThinkingBudgetTokens;MinimumVisibleTokens=$budget.MinimumVisibleTokens
        VisibleResponseAllowanceTokens=$budget.VisibleResponseAllowanceTokens;TemplateReserveTokens=384
        SafetyMarginTokens=192;ContextTokens=$contextTokens;ContextProfileId=$contextProfile.Id
    }
    $leaseAdmission=Enter-Qwen36ConversationRequestLease -ConversationId $ConversationId -RequestId $requestId -PayloadSha256 $requestHash -PreparedData $preparedData -BasePath $BasePath
    if([string]$leaseAdmission.Status -ne 'Admitted'){
        $blockingLease=$leaseAdmission.PreviousLease
        if([string]$leaseAdmission.Status -ceq 'Busy'){
            throw ('Interactive lease Busy: '+[string]$leaseAdmission.Reason+' The current conversation journal was not modified.')
        }
        if($null -ne $blockingLease -and [string]$blockingLease.ConversationId -ceq $ConversationId -and
           [string]$blockingLease.RequestId -cne $requestId){
            throw ('Interactive lease '+[string]$leaseAdmission.Status+': another request for this same conversation owns or is recovering the shared lane. The current conversation journal was not modified. Blocking RequestId='+[string]$blockingLease.RequestId+'.')
        }
        $currentConversation=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
        $alreadyRecorded=@(Get-Qwen36ConversationRequestAdmissionDuplicates -Events $currentConversation.Events -RequestId $requestId)
        # A competing request must never overwrite another request's RequestPending
        # status. Record a rejection only when this RequestId has not already been used.
        if($alreadyRecorded.Count -eq 0){
            [void](Add-Qwen36ConversationEvent -ConversationId $ConversationId -EventType 'RequestRejectedBeforeDispatch' -Data ([ordered]@{
                RequestId=$requestId;UserText=$UserText;Reason=[string]$leaseAdmission.Reason
                AdmissionStatus=[string]$leaseAdmission.Status;GenerationDispatched=$false;BlockingLease=$blockingLease
            }) -BasePath $BasePath)
            if([string]$currentConversation.Metadata.Status -eq 'Active'){
                Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'Active' -Reason ('No generation dispatched: '+[string]$leaseAdmission.Reason) -RequestId $requestId -BasePath $BasePath
            }
        }
        $blockingText=''
        if($null -ne $blockingLease){
            $blockingText=(' Blocking prior RequestId='+[string]$blockingLease.RequestId+
                '; ConversationId='+[string]$blockingLease.ConversationId+
                '; OwnerPid='+[string]$blockingLease.OwnerPid+
                '; LeaseId='+[string]$blockingLease.LeaseId+
                '; DispatchId='+[string]$blockingLease.DispatchId+
                '; Status='+[string]$blockingLease.Status+
                '; UpdatedAtUtc='+[string]$blockingLease.UpdatedAtUtc+'.')
        }
        throw ('Interactive lease '+[string]$leaseAdmission.Status+': '+[string]$leaseAdmission.Reason+$blockingText+' Current RequestId='+$requestId+' was rejected before generation dispatch.')
    }
    $lease=$leaseAdmission.Lease;$dispatchEntered=$false;$leaseFinalized=$false;$conversationTerminalWritten=$false
    try{
        # Revalidate the prepared request and exact global lease identity immediately
        # before the runtime revalidation and the single dispatch entry.
        [void](Assert-Qwen36ConversationRequestMayDispatch -ConversationId $ConversationId -RequestId $requestId -PayloadSha256 $requestHash -Lease $lease -BasePath $BasePath)
        # Revalidate process ownership and the complete API identity contract immediately before dispatch.
        $dispatchRuntime=Get-Qwen36RuntimeIdentityForTurn -StatePath $StatePath -ExpectedApiBaseUri $ApiBaseUri -ExpectedApiModelId $ApiModelId -RuntimeValidator $RuntimeValidator
        if([string]$dispatchRuntime.ApiBaseUri -cne [string]$verifiedRuntime.ApiBaseUri -or [string]$dispatchRuntime.ApiModelId -cne [string]$verifiedRuntime.ApiModelId -or [int]$dispatchRuntime.ContextTokens -ne $contextTokens -or [string]$dispatchRuntime.ContextProfileId -cne [string]$contextProfile.Id){
            throw 'RustingStrata runtime identity or context profile changed between count preflight and generation dispatch.'
        }
        [void](Assert-Qwen36ConversationRequestMayDispatch -ConversationId $ConversationId -RequestId $requestId -PayloadSha256 $requestHash -Lease $lease -BasePath $BasePath)
        $dispatchId=Start-Qwen36InteractiveDispatch -Lease $lease -Route '/v1/chat/completions'
        $dispatchEntered=$true
        $onBytesCommitted={
            param($ByteCount)
            Set-Qwen36InteractiveRequestBytesCommitted -Lease $lease -ByteCount $ByteCount
        }
        if($null -ne $ProgressCallback){& $ProgressCallback ([pscustomobject]@{Stage='Prompt prefill / waiting for first token';ElapsedSeconds=0;InputTokens=$inputTokens;GeneratedCharacters=0;EffectiveOutputTokens=$budget.EffectiveOutputTokens})}
        if($null -ne $CompletionTransport){
            $http=& $CompletionTransport -Uri ($ApiBaseUri+'/v1/chat/completions') -RequestJson $completionRequest.RequestJson -OnBytesCommitted $onBytesCommitted
        }else{
            $encoding=New-Object System.Text.UTF8Encoding($false);$requestBytes=$encoding.GetBytes($completionRequest.RequestJson)
            $http=Invoke-Qwen36InteractiveStreamingHttpRequest -Uri ($ApiBaseUri+'/v1/chat/completions') -RequestBytes $requestBytes -TimeoutSeconds 3600 -OnBytesCommitted $onBytesCommitted -ProgressCallback $ProgressCallback -ApiBaseUri $ApiBaseUri
        }
        if($null -ne $ProgressCallback){& $ProgressCallback ([pscustomobject]@{Stage='Validating response';ElapsedSeconds=0;InputTokens=$inputTokens;GeneratedCharacters=0;EffectiveOutputTokens=$budget.EffectiveOutputTokens})}
        if($http.HttpStatus -lt 200 -or $http.HttpStatus -ge 300){
            [void](Add-Qwen36ConversationEvent -ConversationId $ConversationId -EventType 'RequestTerminalFailure' -Data ([ordered]@{RequestId=$requestId;UserText=$UserText;HttpStatus=$http.HttpStatus;ResponseSha256=$http.Sha256;ResponseBody=$http.Body;Budget=(Get-Qwen36InteractiveBudgetTelemetry -InputTokens $inputTokens -Budget $budget -ContextTokens $contextTokens -ContextProfileId $contextProfile.Id);Reason='Runtime returned a terminal HTTP error response; no retry was made.'}) -BasePath $BasePath)
            $conversationTerminalWritten=$true
            Complete-Qwen36InteractiveLease -Lease $lease -Outcome TerminalFailure -ResponseSha256 $http.Sha256 -HttpStatus $http.HttpStatus -Reason 'Terminal HTTP error response.'
            $leaseFinalized=$true
            Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'Active' -Reason 'The last request returned a terminal HTTP failure. It was not retried.' -RequestId $requestId -BasePath $BasePath
            throw ('RustingStrata returned terminal HTTP '+$http.HttpStatus+': '+$http.Body)
        }
        try{$response=$http.Body|ConvertFrom-Json -ErrorAction Stop}
        catch{
            [void](Add-Qwen36ConversationEvent -ConversationId $ConversationId -EventType 'RequestTerminalFailure' -Data ([ordered]@{RequestId=$requestId;UserText=$UserText;HttpStatus=$http.HttpStatus;ResponseSha256=$http.Sha256;Budget=(Get-Qwen36InteractiveBudgetTelemetry -InputTokens $inputTokens -Budget $budget -ContextTokens $contextTokens -ContextProfileId $contextProfile.Id);Reason='Runtime returned malformed JSON; no retry was made.'}) -BasePath $BasePath)
            $conversationTerminalWritten=$true
            Complete-Qwen36InteractiveLease -Lease $lease -Outcome TerminalFailure -ResponseSha256 $http.Sha256 -HttpStatus $http.HttpStatus -Reason 'Malformed terminal JSON.'
            $leaseFinalized=$true
            Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'Active' -Reason 'The last request returned malformed terminal JSON. It was not retried.' -RequestId $requestId -BasePath $BasePath
            throw 'RustingStrata returned malformed JSON. No automatic retry was made.'
        }
        $httpStreamedMetadata=Get-Qwen36InteractiveProperty -Object $http -Name 'Streamed' -Default $null
        $httpStreamCompleteMetadata=Get-Qwen36InteractiveProperty -Object $http -Name 'StreamComplete' -Default $null
        $httpStreamDoneReceivedMetadata=Get-Qwen36InteractiveProperty -Object $http -Name 'StreamDoneReceived' -Default $null
        $httpWasStreamed=($httpStreamedMetadata -is [bool] -and [bool]$httpStreamedMetadata)
        $httpStreamComplete=($httpStreamCompleteMetadata -is [bool] -and [bool]$httpStreamCompleteMetadata)
        $httpStreamDoneReceived=($httpStreamDoneReceivedMetadata -is [bool] -and [bool]$httpStreamDoneReceivedMetadata)
        $partialChoices=@(Get-Qwen36InteractiveProperty -Object $response -Name 'choices' -Default @())
        $partialChoice=if($partialChoices.Count -gt 0){$partialChoices[0]}else{$null}
        $partialMessage=Get-Qwen36InteractiveProperty -Object $partialChoice -Name 'message' -Default $null
        $partialUsage=Get-Qwen36InteractiveProperty -Object $response -Name 'usage' -Default $null
        $partialDetails=Get-Qwen36InteractiveProperty -Object $partialUsage -Name 'completion_tokens_details' -Default $null
        $partialText=[string](Get-Qwen36InteractiveProperty -Object $partialMessage -Name 'content' -Default '')
        $partialReasoning=[string](Get-Qwen36InteractiveProperty -Object $partialMessage -Name 'reasoning_content' -Default '')
        $partialFinishReason=[string](Get-Qwen36InteractiveProperty -Object $partialChoice -Name 'finish_reason' -Default '')
        $streamReason=[string](Get-Qwen36InteractiveProperty -Object $http -Name 'StreamCompletenessReason' -Default '')
        if(-not (Test-Qwen36InteractiveHasProperty -Object $http -Name 'Streamed')){$streamReason='MissingStreamedMetadata'}
        elseif($httpStreamedMetadata -isnot [bool]){$streamReason='InvalidStreamedMetadataType'}
        elseif(-not $httpWasStreamed){
            if([string]::IsNullOrWhiteSpace($streamReason) -or $streamReason -ceq 'Complete'){$streamReason='NonStreamedResponse'}
        }elseif(-not (Test-Qwen36InteractiveHasProperty -Object $http -Name 'StreamComplete')){
            $streamReason='MissingStreamCompletenessMetadata'
        }elseif($httpStreamCompleteMetadata -isnot [bool]){
            $streamReason='InvalidStreamCompleteMetadataType'
        }elseif(-not $httpStreamComplete){
            if([string]::IsNullOrWhiteSpace($streamReason) -or $streamReason -ceq 'Complete'){$streamReason='IncompleteStream'}
        }elseif(-not (Test-Qwen36InteractiveHasProperty -Object $http -Name 'StreamDoneReceived')){
            $streamReason='MissingDoneSentinelMetadata'
        }elseif($httpStreamDoneReceivedMetadata -isnot [bool]){
            $streamReason='InvalidStreamDoneReceivedMetadataType'
        }elseif(-not $httpStreamDoneReceived){
            $streamReason='MissingDoneSentinel'
        }elseif(-not (Test-Qwen36InteractiveHasProperty -Object $http -Name 'StreamCompletenessReason') -or $streamReason -cne 'Complete'){
            $streamReason='StreamCompletenessNotConfirmed'
        }elseif($partialFinishReason -cne 'stop'){
            $streamReason='UnexpectedFinishReason'
        }
        if(-not $httpWasStreamed -or -not $httpStreamComplete -or -not $httpStreamDoneReceived -or $streamReason -cne 'Complete' -or $partialFinishReason -cne 'stop'){
            [void](Add-Qwen36ConversationEvent -ConversationId $ConversationId -EventType 'RequestTerminalFailure' -Data ([ordered]@{
                RequestId=$requestId
                UserText=$UserText
                HttpStatus=$http.HttpStatus
                ResponseSha256=$http.Sha256
                FinishReason=$partialFinishReason
                CompletionTokens=Get-Qwen36InteractiveProperty -Object $partialUsage -Name 'completion_tokens' -Default $null
                VisibleContentEmpty=[string]::IsNullOrWhiteSpace($partialText)
                ReasoningContentCharacters=$partialReasoning.Length
                ReasoningContentTokens=Get-Qwen36InteractiveProperty -Object $partialDetails -Name 'reasoning_tokens' -Default $null
                RequestMaxTokens=$budget.EffectiveOutputTokens
                ThinkingBudgetTokens=$budget.ThinkingBudgetTokens
                InputTokens=$inputTokens
                RequestedOutputTokens=$budget.RequestedOutputTokens
                TemplateReserveTokens=$budget.TemplateReserveTokens
                SafetyMarginTokens=$budget.SafetyMarginTokens
                ContextTokens=$contextTokens
                ContextProfileId=$contextProfile.Id
                PartialVisibleContentCharacters=$partialText.Length
                VisibleContentPersisted=$false
                Streamed=$httpWasStreamed
                StreamComplete=$httpStreamComplete
                StreamDoneReceived=$httpStreamDoneReceived
                StreamCompletenessReason=$streamReason
                Budget=(Get-Qwen36InteractiveBudgetTelemetry -InputTokens $inputTokens -Budget $budget -ContextTokens $contextTokens -ContextProfileId $contextProfile.Id)
                Reason='The production completion route requires a complete SSE response with finish_reason=stop and [DONE]. Partial content was not saved or reused.'
            }) -BasePath $BasePath)
            $conversationTerminalWritten=$true
            Complete-Qwen36InteractiveLease -Lease $lease -Outcome TerminalFailure -ResponseSha256 $http.Sha256 -HttpStatus $http.HttpStatus -Reason ('SSE completeness contract failed: '+$streamReason)
            $leaseFinalized=$true
            Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'Active' -Reason 'Incomplete or unverified SSE response discarded; no partial assistant text was saved or replayed.' -RequestId $requestId -BasePath $BasePath
            throw ('RustingStrata response did not satisfy the required SSE completion contract ('+$streamReason+'). Partial text was discarded; no automatic retry was made.')
        }
        $choices=@(Get-Qwen36InteractiveProperty -Object $response -Name 'choices' -Default @())
        if($choices.Count -lt 1){
            [void](Add-Qwen36ConversationEvent -ConversationId $ConversationId -EventType 'RequestTerminalFailure' -Data ([ordered]@{RequestId=$requestId;UserText=$UserText;HttpStatus=$http.HttpStatus;ResponseSha256=$http.Sha256;Budget=(Get-Qwen36InteractiveBudgetTelemetry -InputTokens $inputTokens -Budget $budget -ContextTokens $contextTokens -ContextProfileId $contextProfile.Id);Reason='Runtime returned no completion choice.'}) -BasePath $BasePath)
            $conversationTerminalWritten=$true
            Complete-Qwen36InteractiveLease -Lease $lease -Outcome TerminalFailure -ResponseSha256 $http.Sha256 -HttpStatus $http.HttpStatus -Reason 'No completion choice.'
            $leaseFinalized=$true
            Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'Active' -Reason 'The runtime returned no completion choice. It was not retried.' -RequestId $requestId -BasePath $BasePath
            throw 'RustingStrata returned no completion choice. No automatic retry was made.'
        }
        $choice=$choices[0];$message=Get-Qwen36InteractiveProperty -Object $choice -Name 'message' -Default $null
        $assistantText=[string](Get-Qwen36InteractiveProperty -Object $message -Name 'content' -Default '')
        if([string]::IsNullOrWhiteSpace($assistantText)){
            $emptyUsage=Get-Qwen36InteractiveProperty -Object $response -Name 'usage' -Default $null
            $emptyDetails=Get-Qwen36InteractiveProperty -Object $emptyUsage -Name 'completion_tokens_details' -Default $null
            $emptyReasoning=[string](Get-Qwen36InteractiveProperty -Object $message -Name 'reasoning_content' -Default '')
            [void](Add-Qwen36ConversationEvent -ConversationId $ConversationId -EventType 'RequestTerminalFailure' -Data ([ordered]@{RequestId=$requestId;UserText=$UserText;HttpStatus=$http.HttpStatus;ResponseSha256=$http.Sha256;FinishReason=[string](Get-Qwen36InteractiveProperty -Object $choice -Name 'finish_reason' -Default '');CompletionTokens=Get-Qwen36InteractiveProperty -Object $emptyUsage -Name 'completion_tokens' -Default $null;VisibleContentEmpty=$true;ReasoningContentCharacters=$emptyReasoning.Length;ReasoningContentTokens=Get-Qwen36InteractiveProperty -Object $emptyDetails -Name 'reasoning_tokens' -Default $null;RequestMaxTokens=$budget.EffectiveOutputTokens;ThinkingBudgetTokens=$budget.ThinkingBudgetTokens;InputTokens=$inputTokens;RequestedOutputTokens=$budget.RequestedOutputTokens;TemplateReserveTokens=$budget.TemplateReserveTokens;SafetyMarginTokens=$budget.SafetyMarginTokens;ContextTokens=$contextTokens;ContextProfileId=$contextProfile.Id;Budget=(Get-Qwen36InteractiveBudgetTelemetry -InputTokens $inputTokens -Budget $budget -ContextTokens $contextTokens -ContextProfileId $contextProfile.Id);Reason='Runtime returned an empty visible assistant message.'}) -BasePath $BasePath)
            $conversationTerminalWritten=$true
            Complete-Qwen36InteractiveLease -Lease $lease -Outcome TerminalFailure -ResponseSha256 $http.Sha256 -HttpStatus $http.HttpStatus -Reason 'Empty visible assistant message.'
            $leaseFinalized=$true
            Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'Active' -Reason 'The runtime returned an empty visible assistant message. It was not retried.' -RequestId $requestId -BasePath $BasePath
            throw 'RustingStrata returned an empty visible assistant message. No automatic retry was made.'
        }
        $usage=Get-Qwen36InteractiveProperty -Object $response -Name 'usage' -Default $null
        $actualPrompt=Get-Qwen36InteractiveProperty -Object $usage -Name 'prompt_tokens' -Default $null
        $actualCompletion=Get-Qwen36InteractiveProperty -Object $usage -Name 'completion_tokens' -Default $null
        if($null -eq $actualPrompt -or [int]$actualPrompt -ne $inputTokens){
            $mismatchReasoning=[string](Get-Qwen36InteractiveProperty -Object $message -Name 'reasoning_content' -Default '')
            $mismatchUsage=Get-Qwen36InteractiveProperty -Object $response -Name 'usage' -Default $null
            $mismatchDetails=Get-Qwen36InteractiveProperty -Object $mismatchUsage -Name 'completion_tokens_details' -Default $null
            [void](Add-Qwen36ConversationEvent -ConversationId $ConversationId -EventType 'RequestResponseReceived' -Data ([ordered]@{RequestId=$requestId;UserText=$UserText;AssistantText=$assistantText;ReasoningContentCharacters=$mismatchReasoning.Length;ReasoningContentTokens=Get-Qwen36InteractiveProperty -Object $mismatchDetails -Name 'reasoning_tokens' -Default $null;VisibleContentEmpty=$false;CompletionTokens=$actualCompletion;HttpStatus=$http.HttpStatus;ResponseSha256=$http.Sha256;FinishReason=[string](Get-Qwen36InteractiveProperty -Object $choice -Name 'finish_reason' -Default '');PreflightInputTokens=$inputTokens;ActualPromptTokens=[int]$actualPrompt;PromptCountParityPassed=$false;ContextTokens=$contextTokens;ContextProfileId=$contextProfile.Id;RequestedOutputTokens=$budget.RequestedOutputTokens;RequestMaxTokens=$budget.EffectiveOutputTokens;ThinkingBudgetTokens=$budget.ThinkingBudgetTokens;MinimumVisibleTokens=$budget.MinimumVisibleTokens;VisibleResponseAllowanceTokens=$budget.VisibleResponseAllowanceTokens;TemplateReserveTokens=$budget.TemplateReserveTokens;SafetyMarginTokens=$budget.SafetyMarginTokens;Budget=(Get-Qwen36InteractiveBudgetTelemetry -InputTokens $inputTokens -Budget $budget -ContextTokens $contextTokens -ContextProfileId $contextProfile.Id);RequestSha256=$requestHash;DispatchId=$dispatchId}) -BasePath $BasePath)
            $conversationTerminalWritten=$true
            Complete-Qwen36InteractiveLease -Lease $lease -Outcome Completed -ResponseSha256 $http.Sha256 -HttpStatus $http.HttpStatus -Reason 'Terminal response received; prompt usage count differed from preflight.'
            $leaseFinalized=$true
            Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'ParityMismatch' -Reason $(if($null -eq $actualPrompt){'Runtime response omitted usage.prompt_tokens; count-token parity is unverified.'}else{'Runtime usage.prompt_tokens='+[int]$actualPrompt+' differs from preflight input_tokens='+$inputTokens+'.'}) -RequestId $requestId -BasePath $BasePath
            throw 'Response saved, but runtime prompt-token count differs from preflight. Conversation paused for explicit parity acknowledgement.'
        }
        $reasoningContent=[string](Get-Qwen36InteractiveProperty -Object $message -Name 'reasoning_content' -Default '')
        $completionDetails=Get-Qwen36InteractiveProperty -Object $usage -Name 'completion_tokens_details' -Default $null
        $actualFinishReason=[string](Get-Qwen36InteractiveProperty -Object $choice -Name 'finish_reason' -Default '')
        $elapsedSeconds=Get-Qwen36InteractiveProperty -Object $http -Name 'ElapsedSeconds' -Default $null
        [void](Add-Qwen36ConversationEvent -ConversationId $ConversationId -EventType 'RequestResponseReceived' -Data ([ordered]@{RequestId=$requestId;UserText=$UserText;AssistantText=$assistantText;ReasoningContentCharacters=$reasoningContent.Length;ReasoningContentTokens=Get-Qwen36InteractiveProperty -Object $completionDetails -Name 'reasoning_tokens' -Default $null;VisibleContentEmpty=[string]::IsNullOrWhiteSpace($assistantText);CompletionTokens=$actualCompletion;HttpStatus=$http.HttpStatus;ResponseSha256=$http.Sha256;FinishReason=$actualFinishReason;PreflightInputTokens=$inputTokens;ActualPromptTokens=$actualPrompt;PromptCountParityPassed=($null -ne $actualPrompt -and [int]$actualPrompt -eq $inputTokens);ContextTokens=$contextTokens;ContextProfileId=$contextProfile.Id;RequestedOutputTokens=$budget.RequestedOutputTokens;RequestMaxTokens=$budget.EffectiveOutputTokens;ThinkingBudgetTokens=$budget.ThinkingBudgetTokens;MinimumVisibleTokens=$budget.MinimumVisibleTokens;VisibleResponseAllowanceTokens=$budget.VisibleResponseAllowanceTokens;AvailableOutputTokens=$budget.AvailableOutputTokens;TemplateReserveTokens=$budget.TemplateReserveTokens;SafetyMarginTokens=$budget.SafetyMarginTokens;Budget=(Get-Qwen36InteractiveBudgetTelemetry -InputTokens $inputTokens -Budget $budget -ContextTokens $contextTokens -ContextProfileId $contextProfile.Id);RequestSha256=$requestHash;DispatchId=$dispatchId;ElapsedSeconds=$elapsedSeconds;Timings=Get-Qwen36InteractiveProperty -Object $response -Name 'timings' -Default $null}) -BasePath $BasePath)
        $conversationTerminalWritten=$true
        Complete-Qwen36InteractiveLease -Lease $lease -Outcome Completed -ResponseSha256 $http.Sha256 -HttpStatus $http.HttpStatus
        $leaseFinalized=$true
        Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'Active' -Reason '' -RequestId $requestId -BasePath $BasePath
        return [pscustomobject]@{RequestId=$requestId;Text=$assistantText;FinishReason=$actualFinishReason;InputTokens=$inputTokens;OutputTokens=$actualCompletion;Budget=$budget;ContextTokens=$contextTokens;ContextProfileId=$contextProfile.Id;ResponseSha256=$http.Sha256;HttpStatus=$http.HttpStatus;ElapsedSeconds=$elapsedSeconds;Timings=(Get-Qwen36InteractiveProperty -Object $response -Name 'timings' -Default $null)}
    }catch{
        $failure=$_.Exception.Message
        if(-not $leaseFinalized){
            if(-not $dispatchEntered -and [string]$lease.Status -in @('DispatchStarted','RequestBytesCommitted')){$dispatchEntered=$true}
            if($dispatchEntered){
                if(-not $conversationTerminalWritten){
                    try{[void](Add-Qwen36ConversationEvent -ConversationId $ConversationId -EventType 'RequestOutcomeUnknown' -Data ([ordered]@{RequestId=$requestId;UserText=$UserText;Reason=$failure;DispatchId=[string]$lease.DispatchId;NoAutomaticRetry=$true}) -BasePath $BasePath)}catch{}
                    try{Set-Qwen36ConversationStatus -ConversationId $ConversationId -Status 'OutcomeUnknown' -Reason 'A dispatch was entered without durable terminal response evidence. No automatic retry is allowed.' -RequestId $requestId -BasePath $BasePath}catch{}
                }
                try{Complete-Qwen36InteractiveLease -Lease $lease -Outcome OutcomeUnknown -Reason $failure}catch{}
            }else{
                # Persist the conversation-side terminal rejection and restore Active
                # metadata while this process still owns the generation mutex. The
                # global lease is never marked Free before both writes are verified.
                $rejectionPersisted=$false
                $rejectionPersistenceFailure=''
                try{
                    $beforeRejection=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
                    $existingRejections=@($beforeRejection.Events|Where-Object{
                        $_.EventType -eq 'RequestRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $requestId
                    })
                    if($existingRejections.Count -gt 1){throw 'Duplicate conversation pre-dispatch rejection records exist for this RequestId.'}
                    if($existingRejections.Count -eq 0){
                        [void](Add-Qwen36ConversationEvent -ConversationId $ConversationId -EventType 'RequestRejectedBeforeDispatch' -Data ([ordered]@{
                            RequestId=$requestId;ConversationId=$ConversationId;UserText=$UserText;Reason=$failure;NoDispatchEntered=$true;GenerationDispatched=$false
                        }) -BasePath $BasePath)
                    }
                    [void](Ensure-Qwen36ConversationActiveStatusEvent -ConversationId $ConversationId -RequestId $requestId -Reason 'Request was rejected before dispatch; the rejection was durably recorded before lease release.' -BasePath $BasePath)
                    $verifiedRejection=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
                    $verifiedRejections=@($verifiedRejection.Events|Where-Object{
                        $_.EventType -eq 'RequestRejectedBeforeDispatch' -and [string]$_.Data.RequestId -ceq $requestId
                    })
                    $verifiedStatusHistory=Get-Qwen36ConversationRequestStatusHistory -Conversation $verifiedRejection -RequestId $requestId
                    if($verifiedRejections.Count -ne 1 -or [string]$verifiedRejection.Metadata.Status -cne 'Active' -or
                       [string]$verifiedRejection.Metadata.LastRequestId -cne $requestId -or $verifiedStatusHistory.ActiveEvents.Count -ne 1){
                        throw 'Conversation rejection, exact Active metadata, and one matching Active status event could not be verified; the global lease remains blocked.'
                    }
                    $rejectionPersisted=$true
                }catch{
                    $rejectionPersistenceFailure=$_.Exception.Message
                }
                if($rejectionPersisted){
                    # Test-only fault injection point: a worker can terminate here to
                    # prove recovery after conversation persistence but before release.
                    if($null -ne $AfterPreDispatchRejectionPersistedCallback){
                        & $AfterPreDispatchRejectionPersistedCallback ([pscustomobject]@{
                            ConversationId=$ConversationId;RequestId=$requestId;MetadataStatus='Active';RejectionCount=1;ActiveStatusEventCount=1;Stage='BeforeGlobalLeaseRelease'
                        })
                    }
                    try{Complete-Qwen36InteractiveLease -Lease $lease -Outcome RejectedBeforeDispatch -Reason $failure}
                    catch{
                        $leaseFinalizeFailure=$_.Exception.Message
                        try{
                            $heldMutex=$lease.Mutex
                            $lease.Mutex=$null
                            Close-Qwen36LeaseMutex -Mutex $heldMutex -OwnsMutex $true
                        }catch{}
                        $failure+=' Conversation rejection is durable, but global lease finalization reported: '+$leaseFinalizeFailure
                    }
                }else{
                    # Do not write a Free global lease after any conversation-side
                    # persistence failure. Keep the durable Acquired owner identity so
                    # other clients block until this owner exits and recovery can retry.
                    try{
                        $heldMutex=$lease.Mutex
                        $lease.Mutex=$null
                        Close-Qwen36LeaseMutex -Mutex $heldMutex -OwnsMutex $true
                    }catch{}
                    $failure+=' Conversation rejection persistence failed; the global lease remains acquired and fail-closed. Persistence failure: '+$rejectionPersistenceFailure
                }
            }
        }
        throw
    }
}

function Resolve-Qwen36ConversationUnknownOutcome {
    param([Parameter(Mandatory=$true)][string]$ConversationId,[Parameter(Mandatory=$true)][string]$Confirmation,[string]$BasePath='',[string]$ExpectedRequestId='')
    $paths=Get-Qwen36LeasePaths -BasePath $BasePath
    $required='I ACKNOWLEDGE THE PRIOR REQUEST OUTCOME IS UNKNOWN AND WILL NOT RETRY IT'
    if($Confirmation -cne $required){throw 'Exact unknown-outcome acknowledgement text did not match; the conversation remains blocked.'}
    $preConversation=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
    $preRequestId=if(-not [string]::IsNullOrWhiteSpace($ExpectedRequestId)){$ExpectedRequestId}else{[string]$preConversation.Metadata.LastRequestId}
    if($preRequestId -match '^[0-9a-fA-F]{32}$'){
        $preIdentity=Get-Qwen36UnknownOutcomeIdentityEvidence -RequestId $preRequestId -ConversationId $ConversationId -BasePath $BasePath
        if([bool]$preIdentity.IsHistorical){
            if($null -eq $preIdentity.GlobalAcknowledgement){
                throw 'An older request cannot be recovered against a newer active lease without its exact durable global no-retry acknowledgement.'
            }
            [void](Recover-Qwen36ConversationUnknownAcknowledgement -ConversationId $ConversationId -BasePath $BasePath -ExpectedRequestId $preRequestId)
            return
        }
    }
    $mutex=[System.Threading.Mutex]::new($false,$paths.MutexName)
    $owns=$false
    try{
        try{$owns=$mutex.WaitOne(0)}catch [System.Threading.AbandonedMutexException]{$owns=$true}
        if(-not $owns){throw 'Cannot begin a no-retry acknowledgement while another participating interactive client holds the generation lane.'}
        $conversation=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
        $requestId=if(-not [string]::IsNullOrWhiteSpace($ExpectedRequestId)){$ExpectedRequestId}else{[string]$conversation.Metadata.LastRequestId}
        if($requestId -notmatch '^[0-9a-fA-F]{32}$'){throw 'Conversation does not have a valid RequestId for no-retry acknowledgement.'}

        # Shared validation resolves historical requests by their own archive.
        # Historical requests are never acknowledged anew: the exact global no-retry
        # record must already identify their archived LeaseId/DispatchId.
        $identity=Get-Qwen36UnknownOutcomeIdentityEvidence -RequestId $requestId -ConversationId $ConversationId -BasePath $BasePath
        if([bool]$identity.IsHistorical){
            if($null -eq $identity.GlobalAcknowledgement){
                throw 'An older request cannot be newly acknowledged after another lease owns active.json; its exact archived global acknowledgement is required.'
            }
            [void](Recover-Qwen36ConversationUnknownAcknowledgement -ConversationId $ConversationId -BasePath $BasePath -ExpectedRequestId $requestId)
            return
        }

        if([string]$conversation.Metadata.Status -eq 'Active'){
            if($null -eq $identity.ConversationAcknowledgement -or $null -eq $identity.GlobalAcknowledgement){
                throw 'Active conversation metadata is not proof of a completed no-retry acknowledgement; matching conversation and global records are required.'
            }
            [void](Recover-Qwen36ConversationUnknownAcknowledgement -ConversationId $ConversationId -BasePath $BasePath -ExpectedRequestId $requestId -CallerOwnsMutex)
            return
        }
        if([string]$conversation.Metadata.Status -cne 'OutcomeUnknown'){
            throw ('This conversation is not awaiting acknowledgement of an unknown outcome. Current status='+[string]$conversation.Metadata.Status)
        }
        $active=Get-Qwen36LeaseActive -BasePath $BasePath
        if([string]$active.Status -notin @('OutcomeUnknown','OutcomeUnknownAcknowledgementPending') -or
           [string]$active.RequestId -cne $requestId -or [string]$active.ConversationId -cne $ConversationId){
            throw 'The active global lease does not match the exact unknown RequestId/ConversationId; the lane remains blocked.'
        }
        if($null -ne $identity.ConversationAcknowledgement -and $null -eq $identity.GlobalAcknowledgement){
            throw 'Conversation no-retry acknowledgement exists without the exact global acknowledgement.'
        }
        if(Get-Command Resolve-Qwen36RpgCampaignAbandonedLease -ErrorAction SilentlyContinue){
            [void](Resolve-Qwen36RpgCampaignAbandonedLease -ConversationId $ConversationId -RequestId $requestId -Lease (Get-Qwen36LeaseIdentitySummary -Active $active) -LeaseEvents $identity.LeaseEvents -BasePath $BasePath)
        }
        $prepared=@($conversation.Events|Where-Object{
            $_.EventType -eq 'RequestOutcomeUnknownAcknowledgementPrepared' -and [string]$_.Data.RequestId -ceq $requestId
        })
        if($prepared.Count -gt 1){throw 'Duplicate request-scoped acknowledgement intents exist; the generation lane remains blocked.'}
        if($prepared.Count -eq 0){
            [void](Add-Qwen36ConversationEvent -ConversationId $ConversationId -EventType 'RequestOutcomeUnknownAcknowledgementPrepared' -Data ([ordered]@{
                RequestId=$requestId;ConversationId=$ConversationId;LeaseId=$identity.LeaseId;DispatchId=$identity.DispatchId
                PreparedAtUtc=[DateTime]::UtcNow.ToString('o');NoRetry=$true
                Acknowledgement='User explicitly acknowledged that the request outcome is unknown and it must not be replayed.'
            }) -BasePath $BasePath)
        }
        if($null -eq $identity.GlobalAcknowledgement){
            [void](Resolve-Qwen36UnknownLease -Confirmation $Confirmation -BasePath $BasePath -ExpectedRequestId $requestId -ExpectedConversationId $ConversationId -CallerOwnsMutex)
        }
        [void](Recover-Qwen36ConversationUnknownAcknowledgement -ConversationId $ConversationId -BasePath $BasePath -ExpectedRequestId $requestId -CallerOwnsMutex)
    }finally{
        if($owns){try{$mutex.ReleaseMutex()}catch{}}
        $mutex.Dispose()
    }
}

function Get-Qwen36UnresolvedLeaseDisplay {
    param([string]$BasePath='')
    $recovery=Recover-Qwen36AbandonedInteractiveLease -BasePath $BasePath
    $status=[string](Get-Qwen36InteractiveProperty -Object $recovery -Name 'Status' -Default '')
    $phase=[string](Get-Qwen36InteractiveProperty -Object $recovery -Name 'RecoveryPhase' -Default '')
    $reason=[string](Get-Qwen36InteractiveProperty -Object $recovery -Name 'Reason' -Default '')

    if($status -ceq 'Busy' -or $phase -in @('Busy','BusyAfterRecovery')){
        return [pscustomobject]@{
            Status='Busy';RecoveryStatus='Busy';RecoveryPhase='Busy'
            RecoveryVerified=$false;IdentityAvailable=$false
            RecoveryReason='Another participating interactive client holds the generation mutex. This observer has no lease identity.'
        }
    }

    $items=@(Get-Qwen36ConversationList -BasePath $BasePath)
    $acknowledgementFailure=''
    foreach($item in @($items|Where-Object{$_.Status -in @('OutcomeUnknown','Active')})){
        try{
            [void](Recover-Qwen36ConversationUnknownAcknowledgement -ConversationId ([string]$item.ConversationId) -BasePath $BasePath)
        }catch{
            $knownConversationId=[string](Get-Qwen36InteractiveProperty -Object $recovery -Name 'PreviousConversationId' -Default '')
            if(-not [string]::IsNullOrWhiteSpace($knownConversationId) -and
               [string]$item.ConversationId -ceq $knownConversationId){
                $acknowledgementFailure=$_.Exception.Message
            }
        }
    }

    # Free is a lock-consistent result. Never read active.json again after releasing
    # the mutex; a later snapshot could belong to a new participant.
    if($status -ceq 'Free' -or $phase -ceq 'Free'){
        if([string]::IsNullOrWhiteSpace($acknowledgementFailure)){return $null}
        return [pscustomobject]@{
            Status='BlockedUnresolved';RecoveryStatus='BlockedUnresolved'
            RecoveryPhase='RecoveryFailedClosed';RecoveryVerified=$false
            IdentityAvailable=$false;RecoveryReason=$acknowledgementFailure
        }
    }

    if(-not [string]::IsNullOrWhiteSpace($acknowledgementFailure)){$reason=$acknowledgementFailure}
    $lease=Get-Qwen36InteractiveProperty -Object $recovery -Name 'PreviousLease' -Default $null
    if($null -eq $lease){
        return [pscustomobject]@{
            Status='BlockedUnresolved';RecoveryStatus=$status
            RecoveryPhase=$phase;RecoveryVerified=$false
            IdentityAvailable=$false
            RecoveryReason=if(-not [string]::IsNullOrWhiteSpace($reason)){$reason}else{'Recovery did not return a lock-consistent lease identity snapshot.'}
        }
    }
    $summary=Get-Qwen36LeaseIdentitySummary -Active $lease
    $summary|Add-Member -NotePropertyName RecoveryStatus -NotePropertyValue $status -Force
    $summary|Add-Member -NotePropertyName RecoveryReason -NotePropertyValue $reason -Force
    $verified=Get-Qwen36InteractiveProperty -Object $recovery -Name 'RecoveryVerified' -Default $false
    $summary|Add-Member -NotePropertyName RecoveryVerified -NotePropertyValue ([bool]$verified) -Force
    $summary|Add-Member -NotePropertyName RecoveryPhase -NotePropertyValue $phase -Force
    $summary|Add-Member -NotePropertyName PreviousRequestId -NotePropertyValue ([string](Get-Qwen36InteractiveProperty -Object $recovery -Name 'PreviousRequestId' -Default '')) -Force
    $summary|Add-Member -NotePropertyName PreviousConversationId -NotePropertyValue ([string](Get-Qwen36InteractiveProperty -Object $recovery -Name 'PreviousConversationId' -Default '')) -Force
    $summary|Add-Member -NotePropertyName IdentityAvailable -NotePropertyValue $true -Force
    return $summary
}

function Invoke-Qwen36InteractiveLeaseAcknowledgement {
    param([string]$BasePath='')
    $lease=Get-Qwen36UnresolvedLeaseDisplay -BasePath $BasePath
    if($null -eq $lease){
        Write-Host 'No unresolved or blocked global lease is present.' -ForegroundColor Yellow
        return $false
    }
    $identityAvailable=($null -ne $lease.PSObject.Properties['IdentityAvailable'] -and [bool]$lease.IdentityAvailable)
    if(-not $identityAvailable){
        Write-Host ('The generation lane is blocked or busy. Recovery phase: '+[string]$lease.RecoveryPhase+'.') -ForegroundColor Yellow
        Write-Host ([string]$lease.RecoveryReason) -ForegroundColor Red
        Write-Host 'No RequestId, ConversationId or acknowledgement prompt is available for this result.' -ForegroundColor Yellow
        return $false
    }
    if([string]$lease.RecoveryPhase -ceq 'GlobalNoRetryPersistedAwaitingFinalization'){
        Write-Host 'The no-retry acknowledgement is already durable. No second acknowledgement will be requested.' -ForegroundColor Yellow
        Write-Host ([string]$lease.RecoveryReason) -ForegroundColor Red
        return $false
    }
    if([string]$lease.Status -cne 'OutcomeUnknown' -or
       [string]$lease.RecoveryPhase -cne 'UnknownReconciledAwaitingNoRetry' -or
       -not [bool]$lease.RecoveryVerified){
        Write-Host ('Acknowledgement is unavailable. Recovery phase: '+[string]$lease.RecoveryPhase+'. '+[string]$lease.RecoveryReason) -ForegroundColor Red
        return $false
    }
    Write-Host ''
    Write-Host 'PRIOR GENERATION LEASE — NO REPLAY IS PERMITTED' -ForegroundColor Yellow
    Write-Host ('RequestId: '+$lease.RequestId)
    Write-Host ('ConversationId: '+$lease.ConversationId)
    Write-Host ('OwnerPid: '+$lease.OwnerPid+' | LeaseId: '+$lease.LeaseId)
    Write-Host ('DispatchId: '+$lease.DispatchId+' | Status: '+$lease.Status)
    $selected=Read-Host 'Type the exact prior RequestId to select it for no-retry acknowledgement'
    if($selected -cne [string]$lease.RequestId){
        Write-Host 'RequestId did not match. The global generation lane remains blocked.' -ForegroundColor Red
        return $false
    }
    $latest=Get-Qwen36UnresolvedLeaseDisplay -BasePath $BasePath
    if($null -eq $latest){
        Write-Host 'The prior request was finalized while it was selected. No second acknowledgement was required.' -ForegroundColor Yellow
        return $true
    }
    $latestIdentityAvailable=($null -ne $latest.PSObject.Properties['IdentityAvailable'] -and [bool]$latest.IdentityAvailable)
    if(-not $latestIdentityAvailable -or
       [string]$latest.RecoveryPhase -cne 'UnknownReconciledAwaitingNoRetry' -or
       [string]$latest.Status -cne 'OutcomeUnknown' -or
       -not [bool]$latest.RecoveryVerified -or
       [string]$latest.RequestId -cne [string]$lease.RequestId -or
       [string]$latest.ConversationId -cne [string]$lease.ConversationId){
        Write-Host 'The identity-bound blocker changed or became identity-unavailable. No acknowledgement phrase was requested.' -ForegroundColor Yellow
        return $false
    }
    $phrase=Read-Host 'Type exactly: I ACKNOWLEDGE THE PRIOR REQUEST OUTCOME IS UNKNOWN AND WILL NOT RETRY IT'
    try{
        Resolve-Qwen36ConversationUnknownOutcome -ConversationId ([string]$latest.ConversationId) -ExpectedRequestId ([string]$latest.RequestId) -Confirmation $phrase -BasePath $BasePath
        Write-Host 'The exact prior request was acknowledged without retry.' -ForegroundColor Yellow
        return $true
    }catch{
        Write-Host ('Acknowledgement failed; generation remains blocked where not durably acknowledged: '+$_.Exception.Message) -ForegroundColor Red
        return $false
    }
}

function Start-Qwen36ConversationConsole {
    param([Parameter(Mandatory=$true)][string]$StatePath,[string]$BasePath='')
    $runtime=Assert-Qwen36InteractiveRuntime -StatePath $StatePath
    $root=Get-Qwen36BaselineDataRoot -BasePath $BasePath
    Write-Host ''
    Write-Host 'EXPERIMENTAL QWEN3.6 CHAT' -ForegroundColor Cyan
    Write-Host 'This client serializes only participating LocalAI interactive clients. Other programs can still call RustingStrata directly.' -ForegroundColor Yellow
    $profile=Get-Qwen36ContextProfile -ContextTokens ([int]$runtime.ContextTokens)
    Write-Host ('Runtime: RustingStrata 1.8.9 | Context: '+$runtime.ContextTokens+' ('+$profile.Id+') | API slots: 1 | Model: '+$runtime.ApiModelId)
    Write-Host 'No runtime start, model load, or automatic retry will be performed by this chat entry.'
    while($true){
        Write-Host ''
        Write-Host ' 1. New conversation'
        Write-Host ' 2. Open saved conversation'
        Write-Host ' 3. Acknowledge unknown outcome without retry'
        Write-Host ' 4. Acknowledge token-count parity mismatch'
        Write-Host ' 0. Return'
        $choice=Read-Host 'Select'
        switch($choice){
            '1' {
                $conversation=New-Qwen36Conversation -BasePath $root -ContextTokens ([int]$runtime.ContextTokens)
                Write-Host ('Created conversation '+$conversation.Metadata.ConversationId) -ForegroundColor Green
                Invoke-Qwen36ConversationConsole -ConversationId $conversation.Metadata.ConversationId -StatePath $StatePath -ApiBaseUri $runtime.ApiBaseUri -ApiModelId $runtime.ApiModelId -BasePath $root
            }
            '2' {
                $items=@(Get-Qwen36ConversationList -BasePath $root)
                if($items.Count -eq 0){Write-Host 'No saved conversations.' -ForegroundColor Yellow;continue}
                foreach($item in $items){Write-Host ('{0}  {1}  {2}' -f $item.ConversationId,$item.Status,$item.UpdatedAtUtc)}
                $id=Read-Host 'Conversation ID'
                try{Invoke-Qwen36ConversationConsole -ConversationId $id -StatePath $StatePath -ApiBaseUri $runtime.ApiBaseUri -ApiModelId $runtime.ApiModelId -BasePath $root}catch{Write-Host $_.Exception.Message -ForegroundColor Red;[void](Read-Host 'Press Enter')}
            }
            '3' {
                [void](Invoke-Qwen36InteractiveLeaseAcknowledgement -BasePath $root)
                [void](Read-Host 'Press Enter')
            }
            '4' {
                $id=Read-Host 'Conversation ID'
                $phrase=Read-Host 'Type exactly: I ACCEPT THAT TOKEN-COUNT PARITY WAS NOT VERIFIED FOR THIS CONVERSATION'
                try{Confirm-Qwen36ConversationParityMismatch -ConversationId $id -Confirmation $phrase -BasePath $root;Write-Host 'Parity mismatch acknowledged; the original response remains recorded.' -ForegroundColor Yellow}catch{Write-Host $_.Exception.Message -ForegroundColor Red}
                [void](Read-Host 'Press Enter')
            }
            '0' {return}
            default {Write-Host 'Invalid selection.' -ForegroundColor Yellow}
        }
    }
}

function Test-Qwen36ChatReturnCommand {
    param([AllowNull()][string]$InputText)
    return ($InputText -ceq '/back' -or $InputText -ceq '0')
}

function Get-Qwen36ChatCompletionUsageLabel {
    param([AllowNull()]$OutputTokens)
    $value=[string]$OutputTokens
    if($value -notmatch '^\d+$'){return 'actual completion tokens not reported'}
    return ('actual completion tokens '+$value)
}

function Invoke-Qwen36ConversationConsole {
    param([Parameter(Mandatory=$true)][string]$ConversationId,[Parameter(Mandatory=$true)][string]$StatePath,[Parameter(Mandatory=$true)][string]$ApiBaseUri,[Parameter(Mandatory=$true)][string]$ApiModelId,[string]$BasePath='')
    $conversation=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
    $runtime=Assert-Qwen36InteractiveRuntime -StatePath $StatePath
    if([int]$conversation.Metadata.ContextTokens -ne [int]$runtime.ContextTokens){throw ('Saved conversation context '+[int]$conversation.Metadata.ContextTokens+' does not match live runtime context '+[int]$runtime.ContextTokens+'. No request was dispatched.')}
    Write-Host ''
    Write-Host ('Conversation '+$ConversationId+' | Status '+$conversation.Metadata.Status+' | Context '+[int]$conversation.Metadata.ContextTokens) -ForegroundColor Cyan
    foreach($event in $conversation.Events){
        if([string]$event.EventType -eq 'RequestResponseReceived'){
            Write-Host ('YOU: '+[string]$event.Data.UserText)
            Write-Host ('QWEN: '+[string]$event.Data.AssistantText) -ForegroundColor Green
        }
    }
    while($true){
        $inputText=Read-Host 'You (/back or 0 to return)'
        if(Test-Qwen36ChatReturnCommand -InputText $inputText){return}
        if([string]::IsNullOrWhiteSpace($inputText)){continue}
        try{
            $progressWatch=[System.Diagnostics.Stopwatch]::StartNew()
            $progressCallback={
                param($progressState)
                $elapsed=if($null -ne $progressState.PSObject.Properties['ElapsedSeconds'] -and [double]$progressState.ElapsedSeconds -gt 0){[double]$progressState.ElapsedSeconds}else{$progressWatch.Elapsed.TotalSeconds}
                $presentation=Get-Qwen36InteractiveProgressPresentation -ProgressState $progressState -ElapsedSeconds $elapsed
                if($presentation.HasPercent){Write-Progress -Activity 'Qwen chat turn' -Status $presentation.Status -PercentComplete $presentation.PercentComplete}
                else{Write-Progress -Activity 'Qwen chat turn' -Status $presentation.Status}
            }
            try{
                $result=Send-Qwen36ConversationTurn -ConversationId $ConversationId -UserText $inputText -StatePath $StatePath -ApiBaseUri $ApiBaseUri -ApiModelId $ApiModelId -BasePath $BasePath -ProgressCallback $progressCallback
            }finally{Write-Progress -Activity 'Qwen chat turn' -Completed}
            Write-Host ''
            Write-Host $result.Text -ForegroundColor Green
            Write-Host ('[input '+$result.InputTokens+' | completion cap effective/requested '+$result.Budget.EffectiveOutputTokens+'/'+$result.Budget.RequestedOutputTokens+' | '+(Get-Qwen36ChatCompletionUsageLabel -OutputTokens $result.OutputTokens)+' | thinking budget '+$result.Budget.ThinkingBudgetTokens+' | visible-response allowance '+$result.Budget.VisibleResponseAllowanceTokens+' | template reserve 384 | safety margin 192 | context '+$result.ContextTokens+' ('+$result.ContextProfileId+')]') -ForegroundColor DarkGray
        }catch{
            Write-Host ('Chat request stopped: '+$_.Exception.Message) -ForegroundColor Red
            $failedConversation=Get-Qwen36Conversation -ConversationId $ConversationId -BasePath $BasePath
            if([string]$failedConversation.Metadata.Status -in @('OutcomeUnknown','ParityMismatch')){
                Write-Host 'This conversation is paused. Use the corresponding explicit acknowledgement from the chat menu before continuing.' -ForegroundColor Yellow
                return
            }
            $blockingLease=Get-Qwen36UnresolvedLeaseDisplay -BasePath $BasePath
            if($null -ne $blockingLease){
                $identityAvailable=($null -ne $blockingLease.PSObject.Properties['IdentityAvailable'] -and [bool]$blockingLease.IdentityAvailable)
                if($identityAvailable){
                    Write-Host ('Generation is blocked by prior RequestId '+$blockingLease.RequestId+' in conversation '+$blockingLease.ConversationId+'. Use /back, then chat menu option 3 to inspect its verified recovery phase.') -ForegroundColor Yellow
                }else{
                    Write-Host ('Generation is blocked or busy. Recovery phase: '+[string]$blockingLease.RecoveryPhase+'. '+[string]$blockingLease.RecoveryReason) -ForegroundColor Yellow
                    Write-Host 'No RequestId or ConversationId is available; no acknowledgement prompt will be shown.'
                }
                return
            }
        }
    }
}
