[CmdletBinding()]
param(
    [string]$WorkspaceRoot='',
    [switch]$PreflightOnly,
    [int]$TestOnlyInterruptAfterInstallCount=0
)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
if($TestOnlyInterruptAfterInstallCount -lt 0){throw 'Test-only interruption count cannot be negative.'}
if($TestOnlyInterruptAfterInstallCount -gt 0 -and $env:LOCALAI_EXECUTION_CAMPAIGN_INSTALLER_TEST_MODE -ne '1'){
    throw 'The test-only interruption hook is disabled outside the installer lifecycle test harness.'
}
if([string]::IsNullOrWhiteSpace($WorkspaceRoot)){
    $defaultRoot='C:\LocalAI'
    $answer=Read-Host ("LocalAI workspace path [{0}]" -f $defaultRoot)
    if([string]::IsNullOrWhiteSpace($answer)){$WorkspaceRoot=$defaultRoot}else{$WorkspaceRoot=$answer.Trim().Trim('"')}
}
$rootPath=[System.IO.Path]::GetFullPath($WorkspaceRoot)
$payload=Join-Path $PSScriptRoot 'Payload'
$manifestPath=Join-Path $payload 'UpdateManifest.json'
$packageId='LocalAI_ExecutionCampaign_v0.5'
$requiredFiles=@(
    'Launcher/Engine/Benchmarks/StandaloneBenchmarkUtilities.ps1',
    'Launcher/Engine/PipelineEngine.ps1',
    'Launcher/Engine/SelectedModelConfiguration.ps1',
    'Launcher/Engine/Compute/ThermalPacing.ps1',
    'Launcher/Modules/TaskScaleDrift/module.json',
    'Launcher/Modules/TaskScaleDrift/run.ps1',
    'Launcher/Engine/Benchmarks/TaskScaleDriftUtilities.ps1',
    'Config/Benchmarks/TaskScaleDrift/ExecutionPolicy.json',
    'Config/Benchmarks/TaskScaleDrift/Scenes/TaskScaleLadder.json',
    'Config/Benchmarks/TaskScaleDrift/Scenes/SequentialRpgDrift.json',
    'Config/Benchmarks/TaskScaleDrift/Scenes/RefusalCalibration.json',
    'Launcher/Engine/Diagnostics/Test-TaskScaleRuntimeOrchestrationV01.ps1',
    'Launcher/Engine/Diagnostics/Test-TaskScaleThermalPacingV01.ps1',
    'Launcher/Engine/Diagnostics/Test-ThermalPacingCallerContractsV01.ps1',
    'Launcher/Engine/Diagnostics/Test-TemporaryProcessorCeilingTransactionV01.ps1',
    'Launcher/Engine/Diagnostics/Test-Qwen36RustingStrataAutoCleanup.ps1',
    'Launcher/Engine/Diagnostics/Test-Qwen4RustingStrataMenuRouting.ps1',
    'Launcher/Modules/StandaloneBenchmarks/run.ps1',
    'Launcher/Modules/StandaloneBenchmarks/module.json',
    'Launcher/Modules/PipelineRunner/run.ps1',
    'Launcher/Engine/Diagnostics/Test-ThermalPacing.ps1',
    'Launcher/Engine/Diagnostics/Test-MatchedPipelinePilot.ps1',
    'Launcher/Engine/Diagnostics/Test-SelectedModelPresetIntegration.ps1',
    'Launcher/Engine/Diagnostics/Test-BenchmarkCampaignV0160.ps1',
    'Config/Pipelines/Pilot_Kestrel_GemmaControl_v0160.json',
    'Config/Pipelines/Pilot_Kestrel_GemmaDirect_v0170.json',
    'Config/Pipelines/Pilot_Kestrel_PhiSpecialists_v0160.json',
    'Config/Pipelines/Pilot_Causal_GemmaDirect_v0160.json',
    'Config/Pipelines/Pilot_Causal_DeepSeekTraceGemma_v0160.json',
    'Config/Pipelines/Pilot_Semantic_GemmaDirect_v0160.json',
    'Config/Pipelines/Pilot_Semantic_PhiGemma_v0160.json',
    'Config/Benchmarks/Pipelines/Matched_MultiModel_Support_Pilot_v0160.json',
    'Launcher/Engine/Benchmarks/ExecutionCampaignEngine.ps1',
    'Launcher/Engine/Diagnostics/Test-ExecutionCampaignV05.ps1',
    'Launcher/Modules/ExecutionCampaign/run.ps1',
    'Launcher/Modules/ExecutionCampaign/module.json',
    'Launcher/Modules/RuntimeManager/run.ps1',
    'Launcher/Modules/KoboldCpp/run.ps1',
    'Launcher/Modules/Qwen35Inference/module.json',
    'Launcher/Modules/Qwen35Inference/run.ps1',
    'Launcher/Modules/Qwen35Inference/RustingStrataLifecycle.ps1',
    'Launcher/Modules/Qwen35Inference/Hash_Qwen36Model.ps1',
    'Launcher/Modules/Qwen35Inference/Qwen4RustingStrataLifecycle.ps1',
    'Config/InferenceRuntimes/Qwen35RuntimeRegistry.json',
    'Config/Benchmarks/ExecutionCampaign/ExecutionCampaign_v0.5.json',
    'Config/Benchmarks/ExecutionCampaign/SpeculativeEvidence/GEMMA-G0-G5-MATCHED-BM-SYNTH-001.json',
    'Config/Benchmarks/ExecutionCampaign/Scenes/BM-TRACE-001.json',
    'Config/Benchmarks/Standalone/Scenes/BM-TRACK-001.json',
    'Config/Benchmarks/Standalone/Scenes/BM-DISTILL-001.json',
    'Config/Benchmarks/Standalone/Scenes/BM-ROUTE-001.json',
    'Config/Benchmarks/Standalone/Scenes/BM-DISTILL-CONTINUATION-001.json',
    'Tools/Qwen35RuntimeKit/Download_Qwen35_InferenceRuntimes.ps1',
    'Tools/Qwen35RuntimeKit/Download_Qwen35_InferenceRuntimes.bat',
    'Tools/Qwen35RuntimeKit/Build_RustingStrataExperimental.ps1',
    'Tools/Qwen35RuntimeKit/Build_RustingStrataExperimental.bat',
    'Tools/Qwen35RuntimeKit/README_Qwen35_RuntimeKit.txt'
)
# Keep compatibility keys slash-normalized to match manifest paths; normalize only when joining filesystem paths.
$baselineHashes=@{
    'launcher/engine/benchmarks/standalonebenchmarkutilities.ps1'=@(
        '25825e3ed48fe17cd891a2a6a1f762db9dc6c8c4b01f7fc83ce4e82e13d1d335',
        'c53ed0c32ec9ceba106ee39de6dd9ca3b9faaa1952c57510b6af0ee9f54dc49e',
        'bd365bc4a7ae9e7061f586d673fa0754ddc012fb997f7b1f317e3df7b85a682c',
        '1ba293c463091172c057d788e2c23569ff3d318392b5a51cf2a773282b07588d'
    )
    'launcher/engine/pipelineengine.ps1'=@(
        '73f0e7e391db59a005a2fa5a9c6f91fa7a4f6dc099dc67cc1ff609ce9b593d44',
        'ed21b630dbedf5ff597aabdd20eef1dca23d45bab6bacf0571a5a3f6423a28bc',
        '1fc48219bc9865229a744f4b3460f02372cea98770fa75359e1dee33f34c6293',
        'a34b9d03990655ad7672f4e8172036cd571204af2e09e93edcfde61c65323290',
        'c9c867c46ea2a3193b3fff9da9949447a8a34d85'
        # Exact SHA-256 captured by the read-only LocalAI compatibility collector (2026-12-26).
        '7aa79d8f297a5fa32d7dfcddcfbd5715cfece8e4f24620c62e17283588850461'
    )
    'launcher/modules/standalonebenchmarks/run.ps1'=@(
        '75dd3925f7ea7629e9aa212b105acfe05d9a08862e2de0877f7231458a77fd2a',
        '24e5029fce1b0da2e4e8e18980f483e5008048c1d200b6e95da57aa62b9f38e7',
        'da35813009fa7bc5d476c7095cd16bfc4ef172705e06368903a9a2b44c33097d',
        '244524d2eb05807af8294bb10659236bef36ed648e88977757e4d992df3b3484',
        '2c0cefec6126ba63c25939134086d4eac37ae3deb550091c46e7a60e2d5cf21d'
    )
    'launcher/modules/standalonebenchmarks/module.json'=@(
        '34afe275648a786b3a621187dd220963e2f6d7fe086fea8f947905110f84eb01',
        '0f4396df9b78f74272c69fa6c1841820730f9bf9687407522160c958a506090c',
        '3bde04964d23a09e617a67e39499bc9b42adccd7ce15d3facf653080fb6ca1ba',
        '0434596ddb598dc577bc0c4c8b0234b16dbe8a039ada9a71ecb42ef35c8c5c23',
        'c94af540ebabbabe2ca5a42e98a65ae137642d95f810cca2d29929c55726bfad'
    )
    'launcher/modules/pipelinerunner/run.ps1'=@(
        '795e28c375aa8f74e54727a12f0c1b4fdb1e54af471979294b4aefa7cfb5fb2c',
        '4ef22f8c7a75329ef1f2d13b037804e52dc74eed454fd010804e4059f49f585a',
        'e6e9b1083648a9a56adec2bd47769f26ff47d83325f8f8ebbd15c0e05a6bf032',
        '1673a4047850285b840eb8ffb6c3def29410e008977d328e92bf9e4242e69ae2',
        # Exact prior SingleModelLaunchQualification variant reviewed from the user's workspace.
        # Accepted only because this package installs the newer runner with the verified bridge and v0.6 safeguards.
        'e6fadc70639ec515fd98edbada48e0bd16c2069610c77991dbf653dde3af2c25',
        'fe1fe9718418e0f3e59691eb8c7aab53a646a7f6',
        'fd1263277428be3d3031586f3304b32995aff27f'
        # Exact SHA-256 captured by the read-only LocalAI compatibility collector (2026-12-26).
        'b21495e218735f8440682bf4c19ee44411565ddffb06dc12f25cff4e9d7d1f5b'
    )
    'launcher/modules/runtimemanager/run.ps1'=@(
        'f779e33e215e78d660cfef96b22e46131c4a8734',
        '14537d8c049a6fd95fc7479bf2e900b49b52ce8c'
        # Exact SHA-256 captured by the read-only LocalAI compatibility collector (2026-12-26).
        'de35bf364a1714818661174f34e8b4be4cb6ffb74989c5a664626cf2790ff967'
    )
    'launcher/modules/koboldcpp/run.ps1'=@(
        '9e50ed7c1dcb5d9a095fb543b5197ee8f5d41c43'
        # Exact SHA-256 captured by the read-only LocalAI compatibility collector (2026-12-26).
        'c6aa79e6c0b90b595f4947762c5dadad1bba81b750b935d9f8c076e46efbfc96'
    )
    'launcher/modules/qwen35inference/module.json'=@(
        'ece49e7f298f9d0d0c688458ee3c2268a2ea204b'
    )
    'launcher/modules/qwen35inference/run.ps1'=@(
        'd9866d7fb8f61660e65197666159cedce5922459'
        # The local runner is CRLF-normalized by Get-GitBlobSha1 before baseline comparison.
        # Its immutable raw source blob (b7a5b16d3eb20e2a233f761461332715329ffc95) is verified separately by the CI fixture.
        # The package retains smoke reuse and adds guarded cleanup plus the Qwen4 route.
        '0c222d3ae5af5adda98f5c108aeb03e0aac072c9'
    )
    'launcher/modules/qwen35inference/qwen4rustingstratalifecycle.ps1'=@(
        # Exact workstation predecessor from immutable source commit 0e2882bc8e95bf1ad192ef18b41c02557b2d0b0f.
        # Git blob d3a92ebb667892de0437c2d51597a56192d48ea0; exact Windows CRLF predecessor is 30,938 bytes.
        '9f1dcecc67eab0d21faa76a39b3938ce1c08a35ec3e12c92f03ba22a3b7e73a9'
    )
    'config/benchmarks/taskscaledrift/executionpolicy.json'=@(
        # Exact accepted Phase 2.3 predecessor; the compatibility helper normalizes CRLF before matching.
        '9ab3af8a47211069efcd517b789bd996c28814e0'
    )
    'config/benchmarks/taskscaledrift/scenes/taskscaleladder.json'=@(
        # Exact accepted Phase 2.3 scene predecessor, pinned by immutable fixture at commit 33e64c7f977efaa61a9c301a954614da1c122264.
        'b9f508479540024a6cbb786c3d68cc136ebbec70'
    )
    'config/benchmarks/taskscaledrift/scenes/sequentialrpgdrift.json'=@(
        # Exact accepted Phase 2.3 scene predecessor, pinned by immutable fixture at commit 33e64c7f977efaa61a9c301a954614da1c122264.
        'd9b3e1c08f5a35654e9875c47cfb3f26f64f0430'
    )
    'config/benchmarks/taskscaledrift/scenes/refusalcalibration.json'=@(
        # Exact accepted Phase 2.3 scene predecessor, pinned by immutable fixture at commit 33e64c7f977efaa61a9c301a954614da1c122264.
        '5eda7eda7eb3982dd0b650bbb5c02df127c49a10'
    )
    'launcher/modules/qwen35inference/rustingstratalifecycle.ps1'=@(
        '729709c8811a64a80e404cda787a671bc0848329'
    )
    'launcher/modules/qwen35inference/hash_qwen36model.ps1'=@(
        '1064c87fe9ab915ffade985f5b26233a451f9316'
    )
    'config/inferenceruntimes/qwen35runtimeregistry.json'=@(
        '8636314ddd944577e89400312d3554d6e1b5805d'
    )
    'tools/qwen35runtimekit/download_qwen35_inferenceruntimes.ps1'=@(
        '2013896c12616b8177f99e3c1e37b702d2c7f0dc',
        'dd92422f4ee9d2fbc87ff54b7be645553b6247a2'
    )
    'tools/qwen35runtimekit/build_rustingstrataexperimental.ps1'=@(
        '4bc84e9dfe173a226a2943a07e6e4a786bf265ec'
    )
    'tools/qwen35runtimekit/download_qwen35_inferenceruntimes.bat'=@(
        'ac346b19e8a50b9058804fb5e3fc270fff76e8cb'
    )
    'tools/qwen35runtimekit/build_rustingstrataexperimental.bat'=@(
        'f7399c3aec476f3bf18518e8cf4cd4aee1566742'
    )
    'tools/qwen35runtimekit/readme_qwen35_runtimekit.txt'=@(
        '9274419aa7f3fefb4fd56e7adeb204e32fae5b48'
        # Exact SHA-256 captured by the read-only LocalAI compatibility collector (2026-12-26).
        '5c16b11f592ff9cb11a89919aab2615e735e3b533537117950ba7a81f62a6abb'
    )
    'launcher/engine/diagnostics/test-matchedpipelinepilot.ps1'=@(
        '8a54b7440463838613956b57201158e51063a29a',
        'd73a6388b0e0dbf2155225910df449ba4ac24492'
        # Exact SHA-256 captured by the read-only LocalAI compatibility collector (2026-12-26).
        'bb3d835ad99ae121c0bef577b21df474287043792739d232a589e3ffdf2910fd'
    )
    'launcher/engine/benchmarks/executioncampaignengine.ps1'=@(
        '326d93cbee16911379ceac8cab886d0199962778',
        'f82feb52ece81cd429b5addf7e1123c0006cca76',
        '0ce47e53e52aaa9da1881eb76fb5fdda70bd926f',
        'f53fc1f5425fc5cf194af13d1fcbe4d586468064',
        'ccd72e7cf74673f14a7a15c415ca56320d154ca9',
        '7f747e15df4967158953542caf04db122424f064',
        'a0faba9b8395cca8ef9bd80f8991b5f1aac6ffe4',
        '62cf6ea88e1e34b682e61333d649b94cc618ab05',
        '1a728e1dff5860b158c40236f6b1d8120e1792c7',
        # Exact current Execution Campaign engine source approved in PR #8.
        '08d5736e3e25530adc030a01ae0b34806af7bcf4',
        # PM-approved exact historical source from commit ee71e65d777ccd8adbfe62d1e7b78acfdcdddf08 (2026-12-26).
        '281487d1d0374e0b439e5598e30d6d43a5097a08'
    )
    'launcher/engine/diagnostics/test-executioncampaignv05.ps1'=@(
        '975434e814300672448802b61c01103f3ad4f7db',
        'f37ee4b15f00ab9a18dcf5d7bc87634d4942942f',
        '5e70f45961b5e96ed89966c3610f17bf2265c77f',
        'c63c3f0f5d6aef39dc05afa971b9dc6aba5ea07a',
        '9c6b63639cb4d1050cb643b08827a5cff8babcee',
        '61cbd6c921e7f5e5926ee15f71947469f4070842',
        '7f4939ed149c7858ef67ed1e6976658b454f9c16',
        '1ed5164346fae14f46c0b3150a487cd9e607427d',
        'd20c9c0f2aa6dcd2a9673be3da4f912e5e05af46',
        'da50ecbba8a200770a1dc78328d861e7734b66da',
        '0285ca88fa721fdb8952f8e505d545a59c6e7c64',
        '7e35c16cce3089c183a90b05201c816ef2f2d441',
        'a3da9cd4fc3c9dc31c871666ca10a511c8dc1948',
        '45d2e5b5795ea68946c671b17bbedde155bad4f4',
        '6f1982ce815f4494799716f18376d3ea04479b1e'
    )
    'launcher/modules/executioncampaign/run.ps1'=@(
        '5dc2957d608954846bcb9d825cd8402efb01dfa1',
        'd5909f378ad911337343b31180a56ec99e61c994',
        '3bcba731746e7102b0936ce15c97ef39cfa08550',
        'f90ba5e1b778c37bd8797bcf299b0ce0f8fba5b1',
        # Exact current Execution Campaign module source approved in PR #8.
        '0c2c75f90efc87261d94c8e5a5f4aef262897d4f',
        # PM-approved exact historical source from commit ee71e65d777ccd8adbfe62d1e7b78acfdcdddf08 (2026-12-26).
        'bcf1a9686f44297115ffc21aeb8acce434a19071'
    )
    'config/benchmarks/executioncampaign/executioncampaign_v0.5.json'=@(
        '00d7e9faef3015fc60f2660580242a66117def37',
        '3760dac4a164abec771fb53d9b10be65ef46d0ae',
        'a340a07b4023dd0611ec75cfe3d985703923712e',
        '649ddecfa1a38f7599465c2f5dbbcb6e917b5cdb',
        'feb1f668f3f07290a6dd48766245f1b488fd288f'
    )
    'config/benchmarks/standalone/scenes/bm-track-001.json'=@(
        '897dda9defdb8d7d1eb38fcda8e1b020b8832a90'
    )
    'config/benchmarks/standalone/scenes/bm-distill-001.json'=@(
        '0290f480f2344a30d3081fe7510ee54dff2d7894'
    )
    'config/benchmarks/standalone/scenes/bm-route-001.json'=@(
        'fb2607159847a146ba0a158109f7cb3f4364f127'
    )
    'config/benchmarks/standalone/scenes/bm-distill-continuation-001.json'=@(
        'ac7f16bee91df1a4c48fe9757464bd6876cf3d7d'
    )
    'config/pipelines/pilot_kestrel_gemmadirect_v0170.json'=@(
        '1c7e58c4cf71ac1e87a2c8b7593333584964fb00'
    )
    'launcher/modules/executioncampaign/module.json'=@(
        '738847053200c15f6de6118e1850b69d8c74f441'
    )
    'config/benchmarks/executioncampaign/speculativeevidence/gemma-g0-g5-matched-bm-synth-001.json'=@(
        '4cd4ed80db10c6b23c2b79925134cf0d4ba91072'
    )
    # Exact prior payload versions from LocalAI_BenchmarkCampaign_v0.6_install(2).zip.
    'config/benchmarks/pipelines/matched_multimodel_support_pilot_v0160.json'=@(
        'e7ed628167651996d810ce4b65bb85913b3476a75c72e36e8122312fef3b2284'
    )
    'config/pipelines/pilot_causal_deepseektracegemma_v0160.json'=@(
        'ddf9556955f895429c48a1b7a54667dc9d0221f5649475b68f94ab4ac75a8904'
    )
    'config/pipelines/pilot_causal_gemmadirect_v0160.json'=@(
        'f4d7396ed2c7f4f983269e6037fe4ee8ca03419497937b193aeeefb10708d0b8'
    )
    'config/pipelines/pilot_kestrel_gemmacontrol_v0160.json'=@(
        'd825cfcac6b77ccca77107a337cb277967f4610c10738634a914a599dedcd9c3'
    )
    'config/pipelines/pilot_kestrel_phispecialists_v0160.json'=@(
        '441bc0f8ea6c0900c3c385d73f9d1ff0ae7d4d73a6bc8778a0d1cfd62b244f97'
    )
    'config/pipelines/pilot_semantic_gemmadirect_v0160.json'=@(
        'c8940cf88f73fbc3404e26fb4a8adcd4b7acab7491b62aa1480f3a8bca61b738'
    )
    'config/pipelines/pilot_semantic_phigemma_v0160.json'=@(
        '2c9bc36627913969d2db38064688d4ea2f4c775b1bc3aedd79f30e631fe4e5fe'
    )
    'launcher/engine/selectedmodelconfiguration.ps1'=@(
        '53fa8d49577d4231471768028c6d71c71a6f0c2120488b1c235ac3aa1c8ff77b'
    )
    # Existing SHA-256 baseline retained unchanged; exact source provenance pinned to commit 145f7d706d20f2610c8daa61c9680f8f32737eea.
    'launcher/engine/compute/thermalpacing.ps1'=@(
        '380bba39a9f3d31bbf6b26a7b075ac537cc27691c6953774c4fbabc88cb0d2a7'
    )
    'launcher/engine/diagnostics/test-selectedmodelpresetintegration.ps1'=@(
        '747b124a379981c6144091b519ef766d8822e12a8c2d8b684c6d305f1672ae05'
    )
    # Existing SHA-256 baseline retained unchanged; exact source provenance pinned to commit 145f7d706d20f2610c8daa61c9680f8f32737eea.
    'launcher/engine/diagnostics/test-thermalpacing.ps1'=@(
        'edc562d7cec5d7bf7f5a0b0e6808400e4d36720c2c7c75060cce50343273bf52'
    )
    'launcher/engine/diagnostics/test-benchmarkcampaignv0160.ps1'=@(
        'ebc3e9e9b49a88a555d8ce50bd3cff70d60a51fe174d203800a7b3967021fea3',
        # Exact SHA-256 from the previously delivered LocalAI_BenchmarkMenu_v0.7 package.
        'd971e96acffc25d5b97a4c0b71c7b8ef787517ff621ad8f2152da0b3de3c6c3f',
        # Exact SHA-256 of the diagnostic in LocalAI_ExecutionCampaign_v0.5 installer v2.
        '8f43340ef394c0758f9178deb9b3ca8ab9a70f799ac82be5dbd6e898c94d8987'
    )

    'launcher/modules/taskscaledrift/module.json'=@(
        '18e269dfb672a2d6d3f896aab024514953e62ec06313ebd0975d3089bebd3f46'
    )
    'launcher/modules/taskscaledrift/run.ps1'=@(
        '4d1e9f8c73a7490454fccf5baa5b13c7a4c90b7955d50ad75c0cc1477bb7df31'
    )
    'launcher/engine/benchmarks/taskscaledriftutilities.ps1'=@(
        'ad5b69bc0faabb935344fbdc5f6269ff0800e9d7189bbb83be55ddf2e4bdb4ca'
    )
}
function Test-ExactStandaloneWorkbenchV017Pair {
    param(
        [string]$RunnerHash,
        [string]$ModuleHash,
        [string]$ExpectedRunnerHash,
        [string]$ExpectedModuleHash
    )
    $runnerIsExact=([string]$RunnerHash).ToLowerInvariant() -ceq ([string]$ExpectedRunnerHash).ToLowerInvariant()
    $moduleIsExact=([string]$ModuleHash).ToLowerInvariant() -ceq ([string]$ExpectedModuleHash).ToLowerInvariant()
    if($runnerIsExact -xor $moduleIsExact){
        throw 'Only one file from the user-local Standalone Workbench v0.17.0 pair was found. Restore the matching run.ps1 and module.json pair before upgrading. No files have been modified.'
    }
    return ($runnerIsExact -and $moduleIsExact)
}
function Get-ECInstallerPayloadEntries {
    param(
        [object[]]$Entries,
        [bool]$PreserveStandaloneV017=$false
    )
    $selected=@($Entries)
    if($PreserveStandaloneV017){
        $selected=@($Entries | Where-Object {
            $entryKey=([string]$_.Path).Replace('\','/').ToLowerInvariant()
            $entryKey -notin @('launcher/modules/standalonebenchmarks/run.ps1','launcher/modules/standalonebenchmarks/module.json')
        })
        if($selected.Count -ne ($Entries.Count-2)){
            throw 'The preservation rule did not exclude exactly the two standalone module files. No files have been modified.'
        }
    }
    return $selected
}
function Get-FileSha256([string]$Path){
    if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){return ''}
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}
function Get-GitBlobSha1([string]$Path){
    if(-not(Test-Path -LiteralPath $Path -PathType Leaf)){return ''}
    $bytes=[System.IO.File]::ReadAllBytes($Path)
    # Git stores normalized text line endings. Windows checkouts may expand LF to CRLF;
    # normalize only CRLF pairs before calculating the Git object identity.
    $sourceText=[System.Text.Encoding]::UTF8.GetString($bytes)
    $sourceText=$sourceText.Replace("`r`n","`n")
    $bytes=[System.Text.Encoding]::UTF8.GetBytes($sourceText)
    $headerText=('blob {0}' -f $bytes.Length)+[char]0
    $header=[System.Text.Encoding]::ASCII.GetBytes($headerText)
    $stream=New-Object System.IO.MemoryStream
    $algorithm=$null
    try{
        $stream.Write($header,0,$header.Length)
        $stream.Write($bytes,0,$bytes.Length)
        $stream.Position=0
        $algorithm=[System.Security.Cryptography.SHA1]::Create()
        $digest=$algorithm.ComputeHash($stream)
        return ([System.BitConverter]::ToString($digest)).Replace('-','').ToLowerInvariant()
    }finally{
        if($null -ne $algorithm){$algorithm.Dispose()}
        $stream.Dispose()
    }
}
function Get-Json([string]$Path){
    try{return (Get-Content -LiteralPath $Path -Raw -Encoding UTF8|ConvertFrom-Json -ErrorAction Stop)}
    catch{throw ("Invalid JSON: {0} | {1}" -f $Path,$_.Exception.Message)}
}
function Get-SafeRelativePath([string]$Value){
    $relative=$Value.Replace('/','\')
    if([string]::IsNullOrWhiteSpace($relative) -or [System.IO.Path]::IsPathRooted($relative) -or $relative -match '(^|\\)\.\.(\\|$)' -or $relative -match ':' -or $relative.StartsWith('\')){throw ("Unsafe payload path: "+$Value)}
    return $relative
}
function Invoke-InstallerRegression([string]$ScriptPath){
    $powershellExe=Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
    if(-not(Test-Path -LiteralPath $powershellExe -PathType Leaf)){throw 'Windows PowerShell 5.1 executable was not found.'}
    $arguments=@('-NoProfile','-ExecutionPolicy','Bypass','-File',('"{0}"' -f $ScriptPath),'-WorkspaceRoot',('"{0}"' -f $rootPath))
    $process=Start-Process -FilePath $powershellExe -ArgumentList ($arguments -join ' ') -WorkingDirectory $rootPath -Wait -PassThru -NoNewWindow
    if([int]$process.ExitCode -ne 0){throw ("Regression test failed with exit code {0}: {1}" -f $process.ExitCode,$ScriptPath)}
}
if(-not(Test-Path -LiteralPath $rootPath -PathType Container)){throw ("Workspace folder not found: "+$rootPath)}
if(-not(Test-Path -LiteralPath $manifestPath -PathType Leaf)){throw ("Package manifest is missing: "+$manifestPath)}
foreach($dependency in @(
    'Start_LocalAI.bat',
    'Config\Launcher.json',
    'Config\GenerationProfiles\KoboldCpp',
    'Launcher\Engine\PipelineEngine.ps1',
    'Launcher\Modules\PipelineRunner\module.json',
    'Launcher\Modules\RuntimeManager\run.ps1',
    'Launcher\Modules\KoboldCpp\run.ps1'
)){
    if(-not(Test-Path -LiteralPath (Join-Path $rootPath $dependency))){throw ("Required LocalAI dependency missing: "+$dependency)}
}
$standaloneRunnerPath=Join-Path $rootPath 'Launcher\Modules\StandaloneBenchmarks\run.ps1'
$standaloneModulePath=Join-Path $rootPath 'Launcher\Modules\StandaloneBenchmarks\module.json'
$userV017RunnerHash='2c0cefec6126ba63c25939134086d4eac37ae3deb550091c46e7a60e2d5cf21d'
$userV017ModuleHash='c94af540ebabbabe2ca5a42e98a65ae137642d95f810cca2d29929c55726bfad'
$currentStandaloneRunnerHash=Get-FileSha256 $standaloneRunnerPath
$currentStandaloneModuleHash=Get-FileSha256 $standaloneModulePath
$preserveStandaloneV017=Test-ExactStandaloneWorkbenchV017Pair -RunnerHash $currentStandaloneRunnerHash -ModuleHash $currentStandaloneModuleHash -ExpectedRunnerHash $userV017RunnerHash -ExpectedModuleHash $userV017ModuleHash
if($preserveStandaloneV017){
    foreach($dependency in @(
        'Config\Benchmarks\Standalone\Registry.json',
        'Config\Benchmarks\Standalone\Scenes',
        'Config\Benchmarks\Standalone\NightlyExperimentPlan.json',
        'Launcher\Engine\Compute\TemporaryProcessorCeiling.ps1',
        'Launcher\Engine\Compute\ThermalCooldownGate.ps1',
        'Launcher\Engine\Benchmarks\NightlyQualification.ps1',
        'Launcher\Engine\Benchmarks\StandaloneBatchDisposition.ps1',
        'Launcher\Engine\Benchmarks\StandaloneBenchmarkUtilities.ps1'
    )){
        if(-not(Test-Path -LiteralPath (Join-Path $rootPath $dependency))){
            throw ('The recognized Standalone Workbench v0.17.0 requires a dependency that is missing: '+$dependency+'. No files have been modified.')
        }
    }
    $localStandaloneText=Get-Content -LiteralPath $standaloneRunnerPath -Raw -Encoding UTF8
    $localStandaloneModule=Get-Json $standaloneModulePath
    if($localStandaloneText -notmatch 'Get-LocalAIThermalCooldownDecision' -or $localStandaloneText -notmatch 'NightlyQualification.ps1' -or $localStandaloneText -notmatch 'Get-StandaloneBatchDisposition' -or $localStandaloneText -notmatch 'ReasoningTraceOnly'){
        throw 'The recognized v0.17.0 files do not contain the expected cooldown/nightly/evidence safeguards. No files have been modified.'
    }
    if([string]$localStandaloneModule.Version -ne '0.17.0' -or @($localStandaloneModule.RequiredPaths).Count -lt 10){
        throw 'The recognized Standalone Workbench module manifest does not match the expected v0.17.0 contract. No files have been modified.'
    }

    

}
# Convert exact Git blob SHA-1 baselines to the equivalent local SHA-256.
# This supports the previously accepted source snapshots without weakening hash checks.
foreach($key in @($baselineHashes.Keys)){
    $gitBaselines=@($baselineHashes[$key]|Where-Object {[string]$_ -match '^[0-9a-fA-F]{40}$'})
    if($gitBaselines.Count -eq 0){continue}
    $destination=Join-Path $rootPath ([string]$key).Replace('/','\')
    if(-not(Test-Path -LiteralPath $destination -PathType Leaf)){continue}
    $gitBlob=Get-GitBlobSha1 -Path $destination
    if($gitBaselines -contains $gitBlob){
        $sha256=Get-FileSha256 $destination
        $remaining=@($baselineHashes[$key]|Where-Object {[string]$_ -match '^[0-9a-fA-F]{64}$'})
        $baselineHashes[$key]=@($remaining)+@($sha256)
    }
}

$manifest=Get-Json $manifestPath
if([int]$manifest.SchemaVersion -ne 1 -or [string]$manifest.PackageId -ne $packageId){throw 'Package manifest identity/schema mismatch.'}
$entries=@($manifest.Files)
if($entries.Count -ne $requiredFiles.Count){throw ("Manifest file count mismatch. Expected {0}, found {1}." -f $requiredFiles.Count,$entries.Count)}
$manifestHashes=@{}
foreach($entry in $entries){
    $relative=Get-SafeRelativePath ([string]$entry.Path)
    $key=$relative.Replace('\','/').ToLowerInvariant()
    if($manifestHashes.ContainsKey($key)){throw ("Duplicate payload path: "+$relative)}
    if($requiredFiles -notcontains $relative.Replace('\','/')){throw ("Unapproved payload path: "+$relative)}
    $source=Join-Path $payload $relative
    if(-not(Test-Path -LiteralPath $source -PathType Leaf)){throw ("Payload file missing: "+$relative)}
    $length=[long](Get-Item -LiteralPath $source).Length
    $sha=[string]$entry.Sha256
    if($length -ne [long]$entry.Length){throw ("Payload length mismatch: "+$relative)}
    if($sha -notmatch '^[0-9a-fA-F]{64}$' -or (Get-FileSha256 $source) -ne $sha.ToLowerInvariant()){throw ("Payload SHA-256 mismatch: "+$relative)}
    if($relative -like '*.ps1'){
        foreach($byte in [System.IO.File]::ReadAllBytes($source)){if($byte -gt 127){throw ("PowerShell file must be ASCII-only: "+$relative)}}
        $tokens=$null;$parseErrors=$null
        [void][System.Management.Automation.Language.Parser]::ParseFile($source,[ref]$tokens,[ref]$parseErrors)
        if(@($parseErrors).Count -gt 0){throw ("PowerShell syntax error in payload {0}: {1}" -f $relative,(@($parseErrors|ForEach-Object{$_.Message}) -join '; '))}
    }
    if($relative -like '*.json'){[void](Get-Json $source)}
    $manifestHashes[$key]=$sha.ToLowerInvariant()
}
foreach($required in $requiredFiles){
    if(-not $manifestHashes.ContainsKey($required.ToLowerInvariant())){throw ("Required payload omitted from manifest: "+$required)}
}
$actualPayload=@(Get-ChildItem -LiteralPath $payload -File -Recurse -Force|Where-Object{$_.Name -ne 'UpdateManifest.json'}|ForEach-Object{$_.FullName.Substring($payload.Length).TrimStart('\','/').Replace('\','/')})
$expectedSet=@{};foreach($r in $requiredFiles){$expectedSet[$r.ToLowerInvariant()]=$true}
$actualSet=@{};foreach($r in $actualPayload){$actualSet[$r.ToLowerInvariant()]=$true}
$missing=@($requiredFiles|Where-Object{-not $actualSet.ContainsKey($_.ToLowerInvariant())})
$unexpected=@($actualPayload|Where-Object{-not $expectedSet.ContainsKey($_.ToLowerInvariant())})
if($missing.Count -gt 0 -or $unexpected.Count -gt 0){throw ("Payload inventory mismatch. Missing={0}; unmanifested={1}" -f ($missing -join ','),($unexpected -join ','))}

$baselineMismatches=New-Object System.Collections.ArrayList
foreach($key in $baselineHashes.Keys){
    $destination=Join-Path $rootPath ($key.Replace('/','\'))
    $current=Get-FileSha256 $destination
    # A missing path is a new payload addition, not an unsupported installed version.
    if([string]::IsNullOrWhiteSpace($current)){continue}
    $approved=@($baselineHashes[$key])+@($manifestHashes[$key])
    if($approved -notcontains $current){
        $shownCurrent=if([string]::IsNullOrWhiteSpace($current)){'<missing>'}else{$current}
        $supported=(@($baselineHashes[$key])+@($manifestHashes[$key])) -join ', '
        [void]$baselineMismatches.Add(('{0} | current={1} | accepted={2}' -f $key,$shownCurrent,$supported))
    }
}
if($baselineMismatches.Count -gt 0){
    throw ('Unsupported workspace file version(s). No files have been modified:'+ [Environment]::NewLine + ' - ' + ($baselineMismatches -join ([Environment]::NewLine + ' - ')))
}
$installationEntries=@(Get-ECInstallerPayloadEntries -Entries $entries -PreserveStandaloneV017 $preserveStandaloneV017)
$pendingInstallEntries=New-Object System.Collections.ArrayList
foreach($entry in $installationEntries){
    $relative=([string]$entry.Path).Replace('/','\')
    $destination=Join-Path $rootPath $relative
    $current=Get-FileSha256 $destination
    $newHash=[string]$entry.Sha256
    if($current -eq $newHash.ToLowerInvariant()){
        continue
    }
    if($current -ne '' -and -not $baselineHashes.ContainsKey(([string]$entry.Path).ToLowerInvariant())){
        throw ("Refusing to overwrite an unrecognized existing file: "+$relative)
    }
    [void]$pendingInstallEntries.Add($entry)
}
$installationEntries=@($pendingInstallEntries.ToArray())
$runnerText=Get-Content -LiteralPath (Join-Path $payload 'Launcher\Modules\PipelineRunner\run.ps1') -Raw -Encoding UTF8
$standaloneText=Get-Content -LiteralPath (Join-Path $payload 'Launcher\Modules\StandaloneBenchmarks\run.ps1') -Raw -Encoding UTF8
$campaignEngineText=Get-Content -LiteralPath (Join-Path $payload 'Launcher\Engine\Benchmarks\ExecutionCampaignEngine.ps1') -Raw -Encoding UTF8
$qwen4LifecycleText=Get-Content -LiteralPath (Join-Path $payload 'Launcher\Modules\Qwen35Inference\Qwen4RustingStrataLifecycle.ps1') -Raw -Encoding UTF8
$campaignModule=Get-Json (Join-Path $payload 'Launcher\Modules\ExecutionCampaign\module.json')
$qwenModule=Get-Json (Join-Path $payload 'Launcher\Modules\Qwen35Inference\module.json')
if($campaignEngineText -notmatch 'Invoke-ECQwenPhase' -or $campaignEngineText -notmatch 'Invoke-ECLegacyPhase' -or $campaignEngineText -notmatch 'Set-ECJobReview' -or $campaignModule.Id -ne 'integrated-execution-campaign'){throw 'Integrated execution campaign engine/module contract is incomplete.'}
if($qwen4LifecycleText -notmatch '/api/unload' -or $qwen4LifecycleText -notmatch 'PassedForSemanticPilot' -or $qwen4LifecycleText -notmatch 'Test-Qwen4OwnedProcess' -or @($qwenModule.RequiredPaths) -notcontains 'Launcher\Modules\Qwen35Inference\Qwen4RustingStrataLifecycle.ps1'){throw 'Qwen4 runtime ownership or module dependency contract is incomplete.'}
$selectionEngineText=Get-Content -LiteralPath (Join-Path $payload 'Launcher\Engine\SelectedModelConfiguration.ps1') -Raw -Encoding UTF8
if($runnerText -notmatch 'Invoke-PipelineBenchmarkCampaign' -or $runnerText -notmatch 'ReasoningSourceRequired' -or $runnerText -notmatch 'BenchmarkOnly'){throw 'Pipeline pilot runner is missing its campaign, benchmark-menu or trace-source safeguards.'}
if($runnerText -notmatch 'Get-LocalAISelectedModelConfiguration' -or $selectionEngineText -notmatch 'GenerationPresetSidecarSHA256' -or $selectionEngineText -notmatch 'Get-LocalAIPreset'){throw 'Pipeline runner is missing the verified selected-model preset bridge.'}
$taskScaleModule=Get-Json (Join-Path $payload 'Launcher\Modules\TaskScaleDrift\module.json')
$taskScalePolicy=Get-Json (Join-Path $payload 'Config\Benchmarks\TaskScaleDrift\ExecutionPolicy.json')
$taskScaleRunnerText=Get-Content -LiteralPath (Join-Path $payload 'Launcher\Modules\TaskScaleDrift\run.ps1') -Raw -Encoding UTF8
$taskScaleRequiredPaths=@(
    'Config\Benchmarks\TaskScaleDrift\Scenes\TaskScaleLadder.json',
    'Config\Benchmarks\TaskScaleDrift\Scenes\SequentialRpgDrift.json',
    'Config\Benchmarks\TaskScaleDrift\Scenes\RefusalCalibration.json',
    'Launcher\Engine\Benchmarks\TaskScaleDriftUtilities.ps1',
    'Launcher\Engine\PipelineEngine.ps1',
    'Launcher\Modules\RuntimeManager\run.ps1',
    'Launcher\State',
    'Config\Benchmarks\TaskScaleDrift\ExecutionPolicy.json',
    'Launcher\Engine\Compute\ThermalPacing.ps1'
)
if([string]$taskScaleModule.Id -cne 'task-scale-drift-benchmarks' -or [string]$taskScaleModule.Version -cne '0.1.3'){throw 'Task Scale/Drift module identity or version is incomplete.'}
foreach($path in $taskScaleRequiredPaths){if(@($taskScaleModule.RequiredPaths) -notcontains $path){throw ('Task Scale/Drift module manifest omits required dependency: '+$path)}}
if([int]$taskScalePolicy.SchemaVersion -ne 1 -or [string]$taskScalePolicy.ExecutionMode -cne 'Serial' -or [int]$taskScalePolicy.MaxConcurrentGenerations -ne 1){throw 'Task Scale/Drift package execution policy is not serial one-generation-at-a-time.'}
if($taskScaleRunnerText -notmatch 'Get-LocalAIThermalPacingDecision' -or $taskScaleRunnerText -notmatch 'RefusalCalibration' -or $taskScaleRunnerText -notmatch 'TaskScaleRuntimeStartAttempted'){throw 'Task Scale/Drift runtime or pacing contract is incomplete.'}
if(-not $preserveStandaloneV017 -and ($standaloneText -notmatch 'Get-LocalAIThermalPacingDecision' -or $standaloneText -notmatch 'RequestedPostRunIdleSeconds' -or $standaloneText -notmatch 'PostRunIdlePolicy')){throw 'Standalone runner is missing adaptive thermal pacing integration.'}
if($preserveStandaloneV017){
    Write-Host 'Detected the exact user-local Standalone Workbench v0.17.0 pair; the existing cooldown/nightly runner and module manifest will be retained.' -ForegroundColor Cyan
}
if($PreflightOnly){
    Write-Host 'PRE-FLIGHT PASSED. No workspace files were modified.' -ForegroundColor Green
    Write-Host ('Validated {0} payload files and all supported baseline hashes.' -f $entries.Count)
    exit 0
}

$backupRoot=''
if($installationEntries.Count -gt 0){
    $stamp=Get-Date -Format 'yyyyMMdd-HHmmss-fff'
    $backupRoot=Join-Path $rootPath ('Backups\LocalAI_ExecutionCampaign_v0.5\'+$stamp)
    New-Item -ItemType Directory -Path $backupRoot -Force|Out-Null
}
$touched=New-Object System.Collections.ArrayList
$installedCount=0
try{
    foreach($entry in $installationEntries){
        $relative=([string]$entry.Path).Replace('/','\')
        $source=Join-Path $payload $relative
        $destination=[System.IO.Path]::GetFullPath((Join-Path $rootPath $relative))
        $rootPrefix=$rootPath.TrimEnd('\')+'\'
        if(-not $destination.StartsWith($rootPrefix,[System.StringComparison]::OrdinalIgnoreCase)){throw ("Install path escapes LocalAI workspace: "+$relative)}
        $directory=Split-Path -Parent $destination
        if(-not(Test-Path -LiteralPath $directory -PathType Container)){New-Item -ItemType Directory -Path $directory -Force|Out-Null}
        $expectedHash=([string]$entry.Sha256).ToLowerInvariant()
        $backup=''
        if(Test-Path -LiteralPath $destination -PathType Leaf){
            $backup=Join-Path $backupRoot $relative
            $backupDirectory=Split-Path -Parent $backup
            if(-not(Test-Path -LiteralPath $backupDirectory -PathType Container)){New-Item -ItemType Directory -Path $backupDirectory -Force|Out-Null}
            Copy-Item -LiteralPath $destination -Destination $backup -Force
        }
        [void]$touched.Add([pscustomobject]@{Destination=$destination;Backup=$backup;HadOriginal=($backup -ne '');ExpectedInstalledHash=$expectedHash})
        $temporary=$destination+'.'+[Guid]::NewGuid().ToString('N')+'.install.tmp'
        Copy-Item -LiteralPath $source -Destination $temporary -Force
        Move-Item -LiteralPath $temporary -Destination $destination -Force
        if((Get-FileSha256 $destination) -ne ([string]$entry.Sha256).ToLowerInvariant()){throw ("Post-copy hash mismatch: "+$relative)}
        $installedCount++
        Write-Host ("Installed: "+$relative) -ForegroundColor Green
        if($TestOnlyInterruptAfterInstallCount -gt 0 -and $installedCount -ge $TestOnlyInterruptAfterInstallCount){
            throw ("TEST ONLY: simulated interruption after {0} successfully installed payload files." -f $installedCount)
        }
    }
    Invoke-InstallerRegression -ScriptPath (Join-Path $rootPath 'Launcher\Engine\Diagnostics\Test-BenchmarkCampaignV0160.ps1')
    Invoke-InstallerRegression -ScriptPath (Join-Path $rootPath 'Launcher\Engine\Diagnostics\Test-MatchedPipelinePilot.ps1')
    Invoke-InstallerRegression -ScriptPath (Join-Path $rootPath 'Launcher\Engine\Diagnostics\Test-SelectedModelPresetIntegration.ps1')
    Invoke-InstallerRegression -ScriptPath (Join-Path $rootPath 'Launcher\Engine\Diagnostics\Test-ThermalPacing.ps1')
    Invoke-InstallerRegression -ScriptPath (Join-Path $rootPath 'Launcher\Engine\Diagnostics\Test-ExecutionCampaignV05.ps1')
    if($preserveStandaloneV017){
        if((Get-FileSha256 $standaloneRunnerPath) -ne $userV017RunnerHash -or (Get-FileSha256 $standaloneModulePath) -ne $userV017ModuleHash){
            throw 'The preserved Standalone Workbench v0.17.0 files changed during installation.'
        }
    }
    Write-Host ''
    Write-Host 'LocalAI Execution Campaign v0.5 installed and regression-checked.' -ForegroundColor Green
    if($preserveStandaloneV017){
        Write-Host 'Standalone Workbench v0.17.0 was preserved; its existing cooldown and nightly qualification path was not replaced.' -ForegroundColor Cyan
    }
    Write-Host 'Qwen4 remains held until the exact target GGUF/PLE/runtime/API/unload qualification passes.' -ForegroundColor Yellow
    Write-Host 'No model files or external PLE files are copied or modified by this installer.' -ForegroundColor DarkGray
    if($backupRoot){
        Write-Host ('Backup folder: {0}' -f $backupRoot) -ForegroundColor DarkGray
    }else{
        Write-Host 'Workspace payload already matched; no files were rewritten and no backup folder was created.' -ForegroundColor Cyan
    }
    Write-Host 'Restart Start_LocalAI.bat before opening the benchmark modules.' -ForegroundColor Cyan
}catch{
    $installError=$_.Exception.Message
    Write-Host ("INSTALL FAILED: "+$installError) -ForegroundColor Red
    Write-Host 'Attempting rollback of only files changed by this installer.' -ForegroundColor Yellow
    for($index=$touched.Count-1;$index -ge 0;$index--){
        $item=$touched[$index]
        try{
            $currentHash=Get-FileSha256 $item.Destination
            if($currentHash -ne $item.ExpectedInstalledHash){Write-Warning ("Rollback skipped because destination changed after install: "+$item.Destination);continue}
            if($item.HadOriginal -and (Test-Path -LiteralPath $item.Backup -PathType Leaf)){
                $restoreTemp=$item.Destination+'.'+[Guid]::NewGuid().ToString('N')+'.rollback.tmp'
                Copy-Item -LiteralPath $item.Backup -Destination $restoreTemp -Force
                Move-Item -LiteralPath $restoreTemp -Destination $item.Destination -Force
            }elseif(-not $item.HadOriginal){
                Remove-Item -LiteralPath $item.Destination -Force
            }
        }catch{Write-Warning ("Rollback error for {0}: {1}" -f $item.Destination,$_.Exception.Message)}
    }
    throw $installError
}
