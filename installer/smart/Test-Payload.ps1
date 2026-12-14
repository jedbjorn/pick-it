# Run in pwsh after staging. Inspect PE metadata without loading Revit or WPF.
param([Parameter(Mandatory)] [string] $Product, [int[]] $Years = @(2025, 2026, 2027))
$ErrorActionPreference = 'Stop'
function Test-Assembly($Path, $Year, $Runtime) {
    $stream = [IO.File]::OpenRead($Path)
    try {
        $pe = [Reflection.PortableExecutable.PEReader]::new($stream)
        $metadata = [Reflection.Metadata.PEReaderExtensions]::GetMetadataReader($pe)
        $refs = @{}
        foreach ($handle in $metadata.AssemblyReferences) {
            $ref = $metadata.GetAssemblyReference($handle)
            $refs[$metadata.GetString($ref.Name)] = $ref.Version.Major
        }
        if ($refs['RevitAPIUI'] -ne ($Year - 2000) -or $refs['System.Runtime'] -ne $Runtime) {
            throw "Wrong Revit or .NET reference in $Path for Revit $Year and .NET $Runtime"
        }
        Write-Host "Revit $Year / .NET $Runtime verified in $Path"
    } finally {
        if ($pe) { $pe.Dispose() }
        $stream.Dispose()
    }
}
foreach ($year in $Years) {
    $stage = Join-Path $PSScriptRoot "../stage/$year"
    $app = Join-Path $stage $Product
    [xml] $manifest = Get-Content -Raw -LiteralPath (Join-Path $stage "$Product.addin")
    $entry = $manifest.RevitAddIns.AddIn
    if ($year -eq 2027) {
        if ($entry.Assembly -ne "$Product\$Product.Revit.dll" -or $entry.FullClassName -ne "$Product.Revit.App") {
            throw "Invalid direct manifest for $year"
        }
        Test-Assembly (Join-Path $app "$Product.Revit.dll") $year 10
    } else {
        if ($entry.Assembly -ne "$Product\$Product.Loader.dll" -or $entry.FullClassName -ne 'DesignsOS.Revit.RuntimeLoader') {
            throw "Invalid loader manifest for $year"
        }
        Test-Assembly (Join-Path $app "$Product.Loader.dll") $year 8
        foreach ($runtime in 8, 10) {
            Test-Assembly (Join-Path $app "net$runtime/$Product.Revit.dll") $year $runtime
        }
    }
}
