[CmdletBinding()]
param()

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$root = Split-Path -Parent (Split-Path -Parent $here)
$gatewayPath = Join-Path $root 'LocalAI\Launcher\Engine\Coordination\GenerationGateway.ps1'
$tokens=$null;$parseErrors=$null
[void][System.Management.Automation.Language.Parser]::ParseFile($gatewayPath,[ref]$tokens,[ref]$parseErrors)
if ($parseErrors.Count -gt 0) { throw ('Generation Gateway parser errors: ' + (($parseErrors | ForEach-Object Message) -join '; ')) }
. $gatewayPath

$cases = @(
    @('KoboldCpp','/v1/chat/completions',$true),
    @('KoboldCpp','/api/v1/generate',$true),
    @('RustingStrata-1.8.9-Vulkan','/v1/chat/completions',$true),
    @('RustingStrata-1.8.9-Vulkan','/api/v1/generate',$false),
    @('Unknown','/v1/chat/completions',$false),
    @('KoboldCpp','http://127.0.0.1:5001/v1/chat/completions',$false),
    @('KoboldCpp','/admin/shutdown',$false)
)
$count=0
foreach($case in $cases){
    $count++
    $actual=Test-LocalAIGatewayRoutePolicy -RuntimeId $case[0] -Route $case[1]
    if([bool]$actual -ne [bool]$case[2]){throw ('Route policy mismatch: '+$case[0]+' '+$case[1])}
}
Write-Host 'GENERATION GATEWAY ROUTE TESTS PASS' -ForegroundColor Green
Write-Host ('GATEWAY_ROUTE_ASSERTION_COUNT: ' + $count)
Write-Host 'Only the explicitly pinned runtime and relative generation route combinations are accepted.'
