# Invoke from any directory with Quartus bin64 on PATH, or supply -MapExe.
param([string]$MapExe = 'quartus_map.exe',
      [string[]]$Units = @('unified_ram','fetch_unit','memory_controller','pc_controller','if_id_register'))
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$dir = Join-Path $root 'build/member1'
New-Item -ItemType Directory -Force $dir | Out-Null
Push-Location $dir
try {
    $source = Get-Content ../../quartus/processor.qsf |
        Where-Object {$_ -notmatch 'SDC_FILE|processor.vhd|PROJECT_OUTPUT_DIRECTORY'} |
        ForEach-Object {$_ -replace ' ../src/', ' ../../src/'}
    if (!(Test-Path ../../src/common/isa_pkg.vhd)) {
        $source = $source -replace 'src/common/isa_pkg', 'tb/standalone/isa_pkg'
    }
    foreach ($unit in $Units) {
        if ($unit -notmatch '^[a-z0-9_]+$') {throw 'Invalid unit name'}
        $project = "check_$unit"
        (Get-Content ../../quartus/processor.qpf) -replace 'processor',$project |
            Set-Content "$project.qpf" -Encoding ascii
        $source -replace 'ENTITY processor',"ENTITY $unit" |
            Set-Content "$project.qsf" -Encoding ascii
        Add-Content "$project.qsf" 'set_global_assignment -name NUM_PARALLEL_PROCESSORS 2' -Encoding ascii
        if ($unit -eq 'unified_ram') {
            Add-Content "$project.qsf" 'set_parameter -name INIT_MIF "../../programs/member1.mif"' -Encoding ascii
        }
        & $MapExe $project
        if ($LASTEXITCODE) {throw "Analysis failed for $unit"}
    }
} finally { Pop-Location }
