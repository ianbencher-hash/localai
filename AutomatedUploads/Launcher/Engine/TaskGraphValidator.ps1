#requires -Version 5.1
Set-StrictMode -Version 2.0

function Get-LocalAITaskGraphProperty {
    param(
        [AllowNull()]$Object,
        [Parameter(Mandatory=$true)][string]$Name,
        $Default=$null
    )
    if ($null -eq $Object) { return $Default }
    if ($Object -is [System.Collections.IDictionary]) {
        if ($Object.Contains($Name)) { return $Object[$Name] }
        return $Default
    }
    $property = $Object.PSObject.Properties[$Name]
    if ($null -ne $property) { return $property.Value }
    return $Default
}

function Test-LocalAITaskGraphDefinition {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Definition)

    $errors = New-Object System.Collections.ArrayList
    $warnings = New-Object System.Collections.ArrayList
    $schemaVersion = Get-LocalAITaskGraphProperty -Object $Definition -Name 'SchemaVersion' -Default 0
    $graphId = [string](Get-LocalAITaskGraphProperty -Object $Definition -Name 'GraphId' -Default '')
    $obligations = @(Get-LocalAITaskGraphProperty -Object $Definition -Name 'Obligations' -Default @())
    $sourceBindings = @(Get-LocalAITaskGraphProperty -Object $Definition -Name 'SourceBindings' -Default @())
    $tasks = @(Get-LocalAITaskGraphProperty -Object $Definition -Name 'Tasks' -Default @())
    $policy = Get-LocalAITaskGraphProperty -Object $Definition -Name 'PlanningPolicy' -Default $null

    if ([int]$schemaVersion -ne 1) { [void]$errors.Add(('Unsupported task-graph SchemaVersion: {0}; expected 1.' -f $schemaVersion)) }
    if ([string]::IsNullOrWhiteSpace($graphId)) { [void]$errors.Add('GraphId is required.') }
    if ($obligations.Count -eq 0) { [void]$errors.Add('At least one prompt obligation is required.') }
    if ($tasks.Count -eq 0) { [void]$errors.Add('At least one task is required.') }
    if ($null -eq $policy) { [void]$errors.Add('PlanningPolicy is required.') }

    $obligationIndex = @{}
    foreach ($obligation in $obligations) {
        $id = [string](Get-LocalAITaskGraphProperty -Object $obligation -Name 'Id' -Default '')
        $kind = [string](Get-LocalAITaskGraphProperty -Object $obligation -Name 'Kind' -Default '')
        $text = [string](Get-LocalAITaskGraphProperty -Object $obligation -Name 'Text' -Default '')
        if ([string]::IsNullOrWhiteSpace($id)) { [void]$errors.Add('Every obligation requires a non-empty Id.'); continue }
        if ($obligationIndex.ContainsKey($id)) { [void]$errors.Add(('Duplicate obligation Id: {0}.' -f $id)); continue }
        $obligationIndex[$id] = $obligation
        if ([string]::IsNullOrWhiteSpace($kind)) { [void]$errors.Add(('Obligation {0} has no Kind.' -f $id)) }
        if ([string]::IsNullOrWhiteSpace($text)) { [void]$errors.Add(('Obligation {0} has no Text.' -f $id)) }
    }

    $sourceIndex = @{}
    $originalPromptBindingCount = 0
    foreach ($source in $sourceBindings) {
        $id = [string](Get-LocalAITaskGraphProperty -Object $source -Name 'Id' -Default '')
        $type = [string](Get-LocalAITaskGraphProperty -Object $source -Name 'Type' -Default '')
        if ([string]::IsNullOrWhiteSpace($id)) { [void]$errors.Add('Every SourceBinding requires a non-empty Id.'); continue }
        if ($sourceIndex.ContainsKey($id)) { [void]$errors.Add(('Duplicate SourceBinding Id: {0}.' -f $id)); continue }
        $sourceIndex[$id] = $source
        if ($type -eq 'OriginalPrompt') { $originalPromptBindingCount++ }
        if ($type -notin @('OriginalPrompt','ReferenceCollection','ReferenceFile','StructuredState')) {
            [void]$errors.Add(('SourceBinding {0} has unsupported Type {1}.' -f $id,$type))
        }
    }
    if ($originalPromptBindingCount -ne 1) {
        [void]$errors.Add(('Exactly one immutable OriginalPrompt SourceBinding is required; found {0}.' -f $originalPromptBindingCount))
    }

    $taskIndex = @{}
    $taskOrder = @{}
    $coveredObligations = @{}
    for ($i=0; $i -lt $tasks.Count; $i++) {
        $task = $tasks[$i]
        $id = [string](Get-LocalAITaskGraphProperty -Object $task -Name 'Id' -Default '')
        if ([string]::IsNullOrWhiteSpace($id)) { [void]$errors.Add(('Task at position {0} has no Id.' -f $i)); continue }
        if ($taskIndex.ContainsKey($id)) { [void]$errors.Add(('Duplicate task Id: {0}.' -f $id)); continue }
        $taskIndex[$id] = $task
        $taskOrder[$id] = $i
    }

    foreach ($task in $tasks) {
        $id = [string](Get-LocalAITaskGraphProperty -Object $task -Name 'Id' -Default '')
        if ([string]::IsNullOrWhiteSpace($id)) { continue }
        $taskType = [string](Get-LocalAITaskGraphProperty -Object $task -Name 'TaskType' -Default '')
        $role = [string](Get-LocalAITaskGraphProperty -Object $task -Name 'Role' -Default '')
        $objective = [string](Get-LocalAITaskGraphProperty -Object $task -Name 'Objective' -Default '')
        $obligationIds = @(Get-LocalAITaskGraphProperty -Object $task -Name 'ObligationIds' -Default @())
        $dependencies = @(Get-LocalAITaskGraphProperty -Object $task -Name 'DependsOn' -Default @())
        $inputs = @(Get-LocalAITaskGraphProperty -Object $task -Name 'Inputs' -Default @())
        $acceptance = @(Get-LocalAITaskGraphProperty -Object $task -Name 'AcceptanceCriteria' -Default @())
        $outputSchema = Get-LocalAITaskGraphProperty -Object $task -Name 'OutputSchema' -Default $null
        $assignment = Get-LocalAITaskGraphProperty -Object $task -Name 'Assignment' -Default $null

        if ($taskType -notin @('model','deterministic')) { [void]$errors.Add(('Task {0} has unsupported TaskType {1}.' -f $id,$taskType)) }
        if ([string]::IsNullOrWhiteSpace($role)) { [void]$errors.Add(('Task {0} has no Role.' -f $id)) }
        if ([string]::IsNullOrWhiteSpace($objective)) { [void]$errors.Add(('Task {0} has no Objective.' -f $id)) }
        if ($obligationIds.Count -eq 0) { [void]$errors.Add(('Task {0} covers no prompt obligations.' -f $id)) }
        foreach ($obligationIdValue in $obligationIds) {
            $obligationId = [string]$obligationIdValue
            if (-not $obligationIndex.ContainsKey($obligationId)) { [void]$errors.Add(('Task {0} references unknown obligation {1}.' -f $id,$obligationId)) }
            else { $coveredObligations[$obligationId] = $true }
        }
        if ($acceptance.Count -eq 0) { [void]$errors.Add(('Task {0} has no AcceptanceCriteria.' -f $id)) }
        if ($null -eq $outputSchema) { [void]$errors.Add(('Task {0} has no OutputSchema.' -f $id)) }
        else {
            $format = [string](Get-LocalAITaskGraphProperty -Object $outputSchema -Name 'Format' -Default '')
            $fields = @(Get-LocalAITaskGraphProperty -Object $outputSchema -Name 'Fields' -Default @())
            if ($format -ne 'json') { [void]$errors.Add(('Task {0} OutputSchema Format must be json.' -f $id)) }
            if ($fields.Count -eq 0) { [void]$errors.Add(('Task {0} OutputSchema has no Fields.' -f $id)) }
            $fieldNames = @{}
            foreach ($field in $fields) {
                $fieldName = [string](Get-LocalAITaskGraphProperty -Object $field -Name 'Name' -Default '')
                $fieldType = [string](Get-LocalAITaskGraphProperty -Object $field -Name 'Type' -Default '')
                if ([string]::IsNullOrWhiteSpace($fieldName)) { [void]$errors.Add(('Task {0} has an unnamed output field.' -f $id)); continue }
                if ($fieldNames.ContainsKey($fieldName)) { [void]$errors.Add(('Task {0} has duplicate output field {1}.' -f $id,$fieldName)) }
                $fieldNames[$fieldName] = $true
                if ($fieldType -notin @('string','number','integer','boolean','array','object')) {
                    [void]$errors.Add(('Task {0} field {1} has unsupported type {2}.' -f $id,$fieldName,$fieldType))
                }
                $requiredValue = Get-LocalAITaskGraphProperty -Object $field -Name 'Required' -Default $null
                if ($null -eq $requiredValue -or $requiredValue -isnot [bool]) { [void]$errors.Add(('Task {0} field {1} must declare Boolean Required.' -f $id,$fieldName)) }
            }
        }

        if ($taskType -eq 'model') {
            $modelProfileId = [string](Get-LocalAITaskGraphProperty -Object $assignment -Name 'ModelProfileId' -Default '')
            $preset = [string](Get-LocalAITaskGraphProperty -Object $assignment -Name 'GenerationPreset' -Default '')
            $tokenBudget = Get-LocalAITaskGraphProperty -Object $task -Name 'TokenBudget' -Default $null
            $minimum = Get-LocalAITaskGraphProperty -Object $tokenBudget -Name 'MinimumOutputTokens' -Default 0
            $maximum = Get-LocalAITaskGraphProperty -Object $tokenBudget -Name 'MaximumOutputTokens' -Default 0
            $modelFile = [string](Get-LocalAITaskGraphProperty -Object $assignment -Name 'ModelFile' -Default '')
            if ([string]::IsNullOrWhiteSpace($modelProfileId) -and [string]::IsNullOrWhiteSpace($modelFile)) { [void]$errors.Add(('Model task {0} must declare either Assignment.ModelProfileId or Assignment.ModelFile.' -f $id)) }
            if ([string]::IsNullOrWhiteSpace($preset)) { [void]$errors.Add(('Model task {0} has no Assignment.GenerationPreset.' -f $id)) }
            if ([int]$minimum -le 0 -or [int]$maximum -le 0 -or [int]$minimum -gt [int]$maximum) {
                [void]$errors.Add(('Model task {0} has an invalid output TokenBudget.' -f $id))
            }
        }
        elseif ($taskType -eq 'deterministic') {
            $tool = [string](Get-LocalAITaskGraphProperty -Object $assignment -Name 'Tool' -Default '')
            if ([string]::IsNullOrWhiteSpace($tool)) { [void]$errors.Add(('Deterministic task {0} has no Assignment.Tool.' -f $id)) }
        }

        foreach ($dependencyValue in $dependencies) {
            $dependency = [string]$dependencyValue
            if ($dependency -eq $id) { [void]$errors.Add(('Task {0} cannot depend on itself.' -f $id)) }
            elseif (-not $taskIndex.ContainsKey($dependency)) { [void]$errors.Add(('Task {0} has unknown dependency {1}.' -f $id,$dependency)) }
        }

        foreach ($input in $inputs) {
            $kind = [string](Get-LocalAITaskGraphProperty -Object $input -Name 'Kind' -Default '')
            $reference = [string](Get-LocalAITaskGraphProperty -Object $input -Name 'Ref' -Default '')
            if ($kind -eq 'TaskOutput') {
                if (-not $taskIndex.ContainsKey($reference)) { [void]$errors.Add(('Task {0} consumes unknown task output {1}.' -f $id,$reference)); continue }
                if ($dependencies -notcontains $reference) { [void]$errors.Add(('Task {0} consumes {1} without declaring it in DependsOn.' -f $id,$reference)) }
                $field = [string](Get-LocalAITaskGraphProperty -Object $input -Name 'Field' -Default '')
                $upstreamSchema = Get-LocalAITaskGraphProperty -Object $taskIndex[$reference] -Name 'OutputSchema' -Default $null
                $upstreamFields = @(Get-LocalAITaskGraphProperty -Object $upstreamSchema -Name 'Fields' -Default @())
                $knownFields = @($upstreamFields | ForEach-Object { [string](Get-LocalAITaskGraphProperty -Object $_ -Name 'Name' -Default '') })
                if ([string]::IsNullOrWhiteSpace($field) -or $knownFields -notcontains $field) {
                    [void]$errors.Add(('Task {0} consumes unknown output field {1} from task {2}.' -f $id,$field,$reference))
                }
            }
            elseif ($kind -eq 'Source') {
                if (-not $sourceIndex.ContainsKey($reference)) { [void]$errors.Add(('Task {0} references unknown source binding {1}.' -f $id,$reference)) }
            }
            else { [void]$errors.Add(('Task {0} has unsupported input Kind {1}.' -f $id,$kind)) }
        }
    }

    foreach ($obligationId in $obligationIndex.Keys) {
        if (-not $coveredObligations.ContainsKey($obligationId)) { [void]$errors.Add(('Prompt obligation {0} is not assigned to any task.' -f $obligationId)) }
    }

    # Kahn topological pass detects cycles without relying on declaration order.
    $indegree = @{}
    $adjacency = @{}
    foreach ($taskId in $taskIndex.Keys) { $indegree[$taskId] = 0; $adjacency[$taskId] = New-Object System.Collections.ArrayList }
    foreach ($task in $tasks) {
        $taskId = [string](Get-LocalAITaskGraphProperty -Object $task -Name 'Id' -Default '')
        if (-not $taskIndex.ContainsKey($taskId)) { continue }
        $deps = @(Get-LocalAITaskGraphProperty -Object $task -Name 'DependsOn' -Default @())
        foreach ($depValue in $deps) {
            $dep = [string]$depValue
            if ($taskIndex.ContainsKey($dep)) {
                $indegree[$taskId] = [int]$indegree[$taskId] + 1
                [void]$adjacency[$dep].Add($taskId)
            }
        }
    }
    $queue = New-Object System.Collections.ArrayList
    foreach ($taskId in $taskIndex.Keys) { if ([int]$indegree[$taskId] -eq 0) { [void]$queue.Add($taskId) } }
    $visited = 0
    for ($q=0; $q -lt $queue.Count; $q++) {
        $current = [string]$queue[$q]
        $visited++
        foreach ($next in $adjacency[$current]) {
            $indegree[$next] = [int]$indegree[$next] - 1
            if ([int]$indegree[$next] -eq 0) { [void]$queue.Add([string]$next) }
        }
    }
    if ($visited -ne $taskIndex.Count) { [void]$errors.Add('Task dependencies contain a cycle.') }

    if ($null -ne $policy) {
        $maxPlanningPasses = Get-LocalAITaskGraphProperty -Object $policy -Name 'MaxPlanningPasses' -Default 0
        $maxRepairPasses = Get-LocalAITaskGraphProperty -Object $policy -Name 'MaxPlanRepairPasses' -Default 0
        $maxTasks = Get-LocalAITaskGraphProperty -Object $policy -Name 'MaxTasks' -Default 0
        $requireCoverage = Get-LocalAITaskGraphProperty -Object $policy -Name 'RequireCompleteObligationCoverage' -Default $false
        $allowUnassigned = Get-LocalAITaskGraphProperty -Object $policy -Name 'AllowUnassignedObligations' -Default $true
        if ([int]$maxPlanningPasses -ne 1) { [void]$errors.Add('PlanningPolicy.MaxPlanningPasses must be 1.') }
        if ([int]$maxRepairPasses -lt 0 -or [int]$maxRepairPasses -gt 1) { [void]$errors.Add('PlanningPolicy.MaxPlanRepairPasses must be 0 or 1.') }
        if ([int]$maxTasks -lt 1 -or [int]$maxTasks -gt 32 -or $tasks.Count -gt [int]$maxTasks) { [void]$errors.Add('PlanningPolicy.MaxTasks must be 1..32 and at least the declared task count.') }
        if ($requireCoverage -isnot [bool] -or -not $requireCoverage) { [void]$errors.Add('PlanningPolicy.RequireCompleteObligationCoverage must be true.') }
        if ($allowUnassigned -isnot [bool] -or $allowUnassigned) { [void]$errors.Add('PlanningPolicy.AllowUnassignedObligations must be false.') }
    }

    $executionPolicy = Get-LocalAITaskGraphProperty -Object $Definition -Name 'ExecutionPolicy' -Default $null
    if ($null -eq $executionPolicy) { [void]$errors.Add('ExecutionPolicy is required.') }
    else {
        $modelConcurrency = Get-LocalAITaskGraphProperty -Object $executionPolicy -Name 'MaxConcurrentModelTasks' -Default 0
        $deterministicConcurrency = Get-LocalAITaskGraphProperty -Object $executionPolicy -Name 'MaxConcurrentDeterministicTasks' -Default 0
        $preservePrompt = Get-LocalAITaskGraphProperty -Object $executionPolicy -Name 'PreserveOriginalPrompt' -Default $false
        $stopOnUnverified = Get-LocalAITaskGraphProperty -Object $executionPolicy -Name 'StopOnUnverifiedDependency' -Default $false
        $allowFactRewrite = Get-LocalAITaskGraphProperty -Object $executionPolicy -Name 'AllowTasksToRewriteSourceFacts' -Default $true
        if ([int]$modelConcurrency -ne 1) { [void]$errors.Add('ExecutionPolicy.MaxConcurrentModelTasks must be 1 for the current single-runtime policy.') }
        if ([int]$deterministicConcurrency -lt 1 -or [int]$deterministicConcurrency -gt 2) { [void]$errors.Add('ExecutionPolicy.MaxConcurrentDeterministicTasks must be 1 or 2.') }
        if ($preservePrompt -isnot [bool] -or -not $preservePrompt) { [void]$errors.Add('ExecutionPolicy.PreserveOriginalPrompt must be true.') }
        if ($stopOnUnverified -isnot [bool] -or -not $stopOnUnverified) { [void]$errors.Add('ExecutionPolicy.StopOnUnverifiedDependency must be true.') }
        if ($allowFactRewrite -isnot [bool] -or $allowFactRewrite) { [void]$errors.Add('ExecutionPolicy.AllowTasksToRewriteSourceFacts must be false.') }
    }

    return [pscustomobject]@{
        Passed = ($errors.Count -eq 0)
        GraphId = $graphId
        TaskCount = $tasks.Count
        ObligationCount = $obligations.Count
        ErrorCount = $errors.Count
        WarningCount = $warnings.Count
        Errors = @($errors.ToArray())
        Warnings = @($warnings.ToArray())
    }
}
